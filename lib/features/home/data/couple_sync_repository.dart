import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:kabar/core/config/app_config.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';

class UserProfileData {
  const UserProfileData({
    required this.uid,
    required this.displayName,
    this.coupleId,
    this.activeInviteCode,
    this.hasPushTokenOnThisDevice = false,
    this.hasExtraMenus = false,
    this.customPings,
    this.customHeadsUp,
    this.nudgePrefs = const UserNudgePreferences(),
  });

  final String uid;
  final String displayName;
  final String? coupleId;
  final String? activeInviteCode;
  final bool hasPushTokenOnThisDevice;
  final bool hasExtraMenus;
  final List<PingPreset>? customPings;
  final List<HeadsUpPreset>? customHeadsUp;
  final UserNudgePreferences nudgePrefs;
}

class LiveCoupleSnapshot {
  const LiveCoupleSnapshot({
    required this.coupleId,
    required this.memberUids,
    required this.partnerStatus,
    required this.petMood,
    required this.petSpeech,
    required this.petName,
    required this.petVitality,
    required this.totalCheckIns,
    this.myHeadsUp,
    this.myLastRequestAt,
    this.latestPhoto,
  });

  final String coupleId;
  final List<String> memberUids;
  final PartnerStatus partnerStatus;
  final PetMood petMood;
  final String petSpeech;
  final String petName;
  final int petVitality;
  final int totalCheckIns;
  final ActiveHeadsUp? myHeadsUp;
  final DateTime? myLastRequestAt;
  final PolaroidPhoto? latestPhoto;

  bool get isPaired => memberUids.length >= 2;
}

class CoupleSyncRepository {
  CoupleSyncRepository({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  void dispose() {
    _httpClient.close();
  }

  bool get isFirebaseReady => Firebase.apps.isNotEmpty;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  static String todayDateKey([DateTime? now]) {
    final dt = now ?? DateTime.now();
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatClock(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// Ensures updating `couples.nextNudgeDueAt` never pushes back a partner's
  /// earlier heads-up ETA or idle nudge deadline.
  static DateTime computeSafeNextNudgeDueAt({
    required DateTime myCandidate,
    DateTime? partnerEtaAt,
    DateTime? partnerUpdatedAt,
  }) {
    DateTime? partnerBound;
    if (partnerEtaAt != null) {
      partnerBound = partnerEtaAt.add(const Duration(minutes: 5));
    } else if (partnerUpdatedAt != null) {
      partnerBound = partnerUpdatedAt.add(const Duration(hours: 2));
    }
    if (partnerBound != null && partnerBound.isBefore(myCandidate)) {
      return partnerBound;
    }
    return myCandidate;
  }

  static String? _computePartnerCalmBadge(
    Map<String, dynamic>? partnerNudgePrefs,
    DateTime now,
  ) {
    if (partnerNudgePrefs == null) return null;
    final pausedTs = partnerNudgePrefs['pausedUntil'] as Timestamp?;
    if (pausedTs != null && pausedTs.toDate().isAfter(now)) {
      return 'Sedang istirahat';
    }
    final qh = partnerNudgePrefs['quietHours'] as Map<String, dynamic>?;
    if (qh != null && (qh['enabled'] as bool? ?? true)) {
      final start = (qh['start'] as String?) ?? '23:00';
      final end = (qh['end'] as String?) ?? '07:30';
      final offsetMin =
          (qh['timezoneOffsetMinutes'] as num?)?.toInt() ?? 420;
      if (_isClockWithinQuietHours(now, start, end, offsetMin)) {
        return 'Sedang jam tidur';
      }
    }
    return null;
  }

  static bool _isClockWithinQuietHours(
    DateTime now,
    String startHhmm,
    String endHhmm,
    int offsetMinutes,
  ) {
    final startParts = startHhmm.split(':');
    final endParts = endHhmm.split(':');
    final startMin =
        (int.tryParse(startParts.first) ?? 23) * 60 +
        (startParts.length > 1 ? (int.tryParse(startParts[1]) ?? 0) : 0);
    final endMin =
        (int.tryParse(endParts.first) ?? 7) * 60 +
        (endParts.length > 1 ? (int.tryParse(endParts[1]) ?? 30) : 30);
    if (startMin == endMin) return false;

    final localUtc = now.toUtc().add(Duration(minutes: offsetMinutes));
    final currentMin = localUtc.hour * 60 + localUtc.minute;
    if (startMin > endMin) {
      return currentMin >= startMin || currentMin < endMin;
    }
    return currentMin >= startMin && currentMin < endMin;
  }

  Stream<UserProfileData?> watchUserProfile(String uid) {
    if (!isFirebaseReady) return Stream<UserProfileData?>.value(null);
    final deviceKey = AuthRepository.currentDeviceKey();

    return _firestore.collection('users').doc(uid).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) {
        return UserProfileData(uid: uid, displayName: 'Kamu');
      }
      final data = snap.data()!;
      final tokens = data['fcmTokens'] as Map<String, dynamic>?;
      final presets = data['customPresets'] as Map<String, dynamic>?;
      final qh = data['quietHours'] as Map<String, dynamic>?;
      final ns = data['nudgeSettings'] as Map<String, dynamic>?;

      List<PingPreset>? customPings;
      if (presets?['pings'] is List) {
        customPings = (presets!['pings'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(PingPreset.fromJson)
            .where((p) => p.label.trim().isNotEmpty)
            .toList();
      }

      List<HeadsUpPreset>? customHeadsUp;
      if (presets?['headsUp'] is List) {
        customHeadsUp = (presets!['headsUp'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(HeadsUpPreset.fromJson)
            .where((p) => p.label.trim().isNotEmpty)
            .toList();
      }

      final pausedTs = ns?['pausedUntil'] as Timestamp?;
      final rawIdleHours = ns?['idleNudgeHours'];
      final idleHours = rawIdleHours is num ? rawIdleHours.toInt() : 4;
      final intensity = NudgeIntensity.fromWire(ns?['intensity'] as String?);

      final deviceEntry = tokens?[deviceKey];
      final hasTokenForThisDevice = deviceEntry is Map
          ? ((deviceEntry['token'] as String?)?.trim().isNotEmpty ?? false)
          : (deviceEntry is String && deviceEntry.trim().isNotEmpty);

      return UserProfileData(
        uid: uid,
        displayName: (data['displayName'] as String?)?.trim().isNotEmpty == true
            ? (data['displayName'] as String).trim()
            : 'Kamu',
        coupleId: data['coupleId'] as String?,
        activeInviteCode: data['activeInviteCode'] as String?,
        hasPushTokenOnThisDevice: hasTokenForThisDevice,
        hasExtraMenus: data['extraMenus'] == true,
        customPings: (customPings != null && customPings.isNotEmpty)
            ? customPings
            : null,
        customHeadsUp: (customHeadsUp != null && customHeadsUp.isNotEmpty)
            ? customHeadsUp
            : null,
        nudgePrefs: UserNudgePreferences(
          quietHoursEnabled: qh?['enabled'] as bool? ?? true,
          quietStart: (qh?['start'] as String?) ?? '23:00',
          quietEnd: (qh?['end'] as String?) ?? '07:30',
          idleNudgeEnabled: ns?['idleNudgeEnabled'] as bool? ?? true,
          idleNudgeHours: idleHours.clamp(2, 8),
          intensity: intensity,
          pausedUntil: pausedTs?.toDate(),
        ),
      );
    });
  }

  Stream<LiveCoupleSnapshot?> watchCouple({
    required String coupleId,
    required String myUid,
  }) {
    if (!isFirebaseReady) return Stream<LiveCoupleSnapshot?>.value(null);
    return _firestore.collection('couples').doc(coupleId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      final now = DateTime.now();
      final data = snap.data()!;
      final memberUids = List<String>.from(
        (data['memberUids'] as List<dynamic>?) ?? const [],
      );
      final members =
          (data['members'] as Map<String, dynamic>?) ?? <String, dynamic>{};

      final partnerUid = memberUids.firstWhere(
        (id) => id != myUid,
        orElse: () => '',
      );
      final partnerMap = partnerUid.isNotEmpty
          ? (members[partnerUid] as Map<String, dynamic>?)
          : null;
      final myMap = members[myUid] as Map<String, dynamic>?;

      final partnerName =
          (partnerMap?['displayName'] as String?)?.trim().isNotEmpty == true
              ? (partnerMap!['displayName'] as String).trim()
              : 'Pasangan';
      final partnerEmoji = (partnerMap?['statusEmoji'] as String?) ?? 'heart';
      final partnerLabel =
          (partnerMap?['statusLabel'] as String?) ?? 'Belum ada kabar hari ini';
      final rawPartnerNote = (partnerMap?['statusNote'] as String?)?.trim();
      final partnerNote =
          (rawPartnerNote != null && rawPartnerNote.isNotEmpty)
              ? KabarIconMapper.cleanUiText(rawPartnerNote)
              : null;
      final partnerUpdatedTs = partnerMap?['lastCheckInAt'] as Timestamp?;
      final partnerEtaTs = partnerMap?['etaAt'] as Timestamp?;
      final partnerMode = (partnerMap?['mode'] as String?) ?? 'idle';
      final partnerEtaDate =
          (partnerMode == 'heads_up' && partnerEtaTs != null)
              ? partnerEtaTs.toDate()
              : null;
      final partnerCalmBadge = _computePartnerCalmBadge(
        partnerMap?['nudgePrefs'] as Map<String, dynamic>?,
        now,
      );

      ActiveHeadsUp? myHeadsUp;
      if (myMap != null && myMap['mode'] == 'heads_up') {
        final myEtaTs = myMap['etaAt'] as Timestamp?;
        if (myEtaTs != null) {
          final rawMyNote = (myMap['statusNote'] as String?)?.trim();
          myHeadsUp = ActiveHeadsUp(
            emoji: (myMap['statusEmoji'] as String?) ?? 'code',
            label: (myMap['statusLabel'] as String?) ?? 'Lagi sibuk',
            eta: myEtaTs.toDate(),
            note: (rawMyNote != null && rawMyNote.isNotEmpty)
                ? KabarIconMapper.cleanUiText(rawMyNote)
                : null,
          );
        }
      }

      final myLastRequestTs = myMap?['lastRequestAt'] as Timestamp?;

      final petMap = data['pet'] as Map<String, dynamic>?;
      final petName = (petMap?['name'] as String?)?.trim().isNotEmpty == true
          ? (petMap!['name'] as String).trim()
          : 'Mochi';
      final rawTotal = petMap?['totalCheckIns'];
      final totalCheckIns = rawTotal is num ? rawTotal.toInt() : 0;
      final rawVitality = petMap?['vitality'];
      final lastInteractionTs = petMap?['lastInteractionAt'] as Timestamp?;

      int vitality = rawVitality is num ? rawVitality.toInt() : 80;
      if (lastInteractionTs != null) {
        final quietHours = now.difference(lastInteractionTs.toDate()).inHours;
        if (quietHours > 6) {
          vitality = (vitality - ((quietHours - 6) * 2)).clamp(35, 100);
        }
      }

      final rawMood = (petMap?['mood'] as String?) ?? 'happy';
      final isLateNight = now.hour >= 23 || now.hour < 6;
      final petMood = isLateNight
          ? PetMood.sleepy
          : switch (rawMood) {
              'calm' => PetMood.calm,
              'sleepy' => PetMood.sleepy,
              'lonely' => PetMood.lonely,
              _ => PetMood.happy,
            };

      final petSpeech = switch (petMood) {
        PetMood.calm => 'Lagi nemenin fokus.',
        PetMood.sleepy => 'Lagi tidur. Jangan berisik.',
        PetMood.lonely => 'Sepi amat hari ini.',
        PetMood.happy => 'Aman. Kalian akur.',
      };

      final rawLatestPhoto = data['latestPhoto'] as Map<String, dynamic>?;
      final latestPhotoId = (rawLatestPhoto?['id'] as String?)?.trim() ?? '';
      final latestPhoto = (rawLatestPhoto != null && latestPhotoId.isNotEmpty)
          ? PolaroidPhoto.fromMap(
              id: latestPhotoId,
              coupleId: coupleId,
              map: rawLatestPhoto,
            )
          : null;

      return LiveCoupleSnapshot(
        coupleId: coupleId,
        memberUids: memberUids,
        partnerStatus: PartnerStatus(
          partnerName: partnerName,
          emoji: partnerEmoji,
          statusLabel: KabarIconMapper.cleanUiText(partnerLabel),
          updatedAgoLabel: partnerUpdatedTs != null
              ? formatClock(partnerUpdatedTs.toDate())
              : 'Belum ada kabar',
          updatedAt: partnerUpdatedTs?.toDate(),
          etaLabel: partnerEtaDate != null
              ? 's/d ${formatClock(partnerEtaDate)}'
              : null,
          etaAt: partnerEtaDate,
          note: partnerNote,
          partnerCalmBadge: partnerCalmBadge,
        ),
        petMood: petMood,
        petSpeech: petSpeech,
        petName: petName,
        petVitality: vitality,
        totalCheckIns: totalCheckIns,
        myHeadsUp: myHeadsUp,
        myLastRequestAt: myLastRequestTs?.toDate(),
        latestPhoto: latestPhoto,
      );
    });
  }

  Stream<List<JournalEvent>> watchTodayEvents({
    required String coupleId,
    required String myUid,
  }) {
    if (!isFirebaseReady) return Stream<List<JournalEvent>>.value(const []);

    return _firestore
        .collection('couples')
        .doc(coupleId)
        .collection('events')
        .orderBy('createdAt', descending: true)
        .limit(12)
        .snapshots()
        .map((snap) {
      // Evaluate today's dateKey on EVERY snapshot so midnight rollover works seamlessly
      final todayKey = todayDateKey();
      final result = <JournalEvent>[];
      for (final doc in snap.docs) {
        final d = doc.data();
        if (d['dateKey'] != todayKey) continue;
        final actorUid = d['actorUid'] as String? ?? '';
        final actorName =
            actorUid == myUid ? 'Kamu' : ((d['actorName'] as String?) ?? 'Dia');
        final createdTs = d['createdAt'] as Timestamp?;
        result.add(
          JournalEvent(
            id: doc.id,
            actorLabel: actorName,
            emoji: (d['emoji'] as String?) ?? 'wave',
            text: KabarIconMapper.cleanUiText((d['text'] as String?) ?? ''),
            timestampLabel: createdTs != null
                ? formatClock(createdTs.toDate())
                : formatClock(DateTime.now()),
          ),
        );
        if (result.length >= 5) break;
      }
      return result;
    });
  }

  Future<void> sendPing({
    required String coupleId,
    required String uid,
    required String displayName,
    required PingPreset preset,
    DateTime? partnerEtaAt,
    DateTime? partnerUpdatedAt,
  }) async {
    final now = DateTime.now();
    final nextDue = computeSafeNextNudgeDueAt(
      myCandidate: now.add(const Duration(hours: 2)),
      partnerEtaAt: partnerEtaAt,
      partnerUpdatedAt: partnerUpdatedAt,
    );
    final coupleRef = _firestore.collection('couples').doc(coupleId);
    final eventRef = coupleRef.collection('events').doc();
    final batch = _firestore.batch();

    batch.update(coupleRef, {
      'members.$uid.displayName': displayName,
      'members.$uid.mode': 'idle',
      'members.$uid.statusEmoji': preset.emoji,
      'members.$uid.statusLabel': preset.label,
      'members.$uid.statusNote': null,
      'members.$uid.etaAt': null,
      'members.$uid.lastCheckInAt': FieldValue.serverTimestamp(),
      'members.$uid.nudgeLevel': 0,
      'members.$uid.nudgeReason': null,
      'members.$uid.lastPing': {
        'emoji': preset.emoji,
        'label': preset.label,
        'at': FieldValue.serverTimestamp(),
      },
      'pet.mood': 'happy',
      'pet.vitality': 92,
      'pet.totalCheckIns': FieldValue.increment(1),
      'pet.lastInteractionAt': FieldValue.serverTimestamp(),
      'nextNudgeDueAt': Timestamp.fromDate(nextDue),
    });

    batch.set(eventRef, {
      'actorUid': uid,
      'actorName': displayName,
      'type': 'ping',
      'emoji': preset.emoji,
      'text': preset.label,
      'etaAt': null,
      'dateKey': todayDateKey(now),
      'expiresAt': Timestamp.fromDate(now.add(const Duration(days: 7))),
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    final pushEmoji = KabarIconMapper.pushEmojiFor(preset.emoji);
    await _notifyPartner(
      coupleId: coupleId,
      title: '$displayName $pushEmoji',
      body: preset.label,
      action: 'home',
      tag: 'brb-ping-${now.millisecondsSinceEpoch}',
    );
  }

  Future<void> sendMoodCheckIn({
    required String coupleId,
    required String uid,
    required String displayName,
    required String moodLabel,
    required String defaultPushBody,
    String? note,
    DateTime? partnerEtaAt,
    DateTime? partnerUpdatedAt,
  }) async {
    final now = DateTime.now();
    final nextDue = computeSafeNextNudgeDueAt(
      myCandidate: now.add(const Duration(hours: 2)),
      partnerEtaAt: partnerEtaAt,
      partnerUpdatedAt: partnerUpdatedAt,
    );
    final cleanMood = KabarIconMapper.cleanUiText(moodLabel);
    final cleanNote = (note != null && note.trim().isNotEmpty)
        ? KabarIconMapper.cleanUiText(note.trim())
        : null;
    final trimmedNote = cleanNote != null && cleanNote.length > 120
        ? cleanNote.substring(0, 120)
        : cleanNote;

    final coupleRef = _firestore.collection('couples').doc(coupleId);
    final eventRef = coupleRef.collection('events').doc();
    final batch = _firestore.batch();

    batch.update(coupleRef, {
      'members.$uid.displayName': displayName,
      'members.$uid.mode': 'idle',
      'members.$uid.statusEmoji': 'need',
      'members.$uid.statusLabel': cleanMood,
      'members.$uid.statusNote': trimmedNote,
      'members.$uid.etaAt': null,
      'members.$uid.lastCheckInAt': FieldValue.serverTimestamp(),
      'members.$uid.nudgeLevel': 0,
      'members.$uid.nudgeReason': null,
      'members.$uid.lastPing': {
        'emoji': 'need',
        'label': cleanMood,
        'at': FieldValue.serverTimestamp(),
      },
      'pet.mood': 'lonely',
      'pet.vitality': 84,
      'pet.totalCheckIns': FieldValue.increment(1),
      'pet.lastInteractionAt': FieldValue.serverTimestamp(),
      'nextNudgeDueAt': Timestamp.fromDate(nextDue),
    });

    batch.set(eventRef, {
      'actorUid': uid,
      'actorName': displayName,
      'type': 'mood',
      'emoji': 'need',
      'text': trimmedNote != null ? '$cleanMood: $trimmedNote' : cleanMood,
      'etaAt': null,
      'dateKey': todayDateKey(now),
      'expiresAt': Timestamp.fromDate(now.add(const Duration(days: 7))),
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    await _notifyPartner(
      coupleId: coupleId,
      title: '$displayName ${cleanMood.toLowerCase()} 🤍',
      body: trimmedNote ?? defaultPushBody,
      action: 'home',
      tag: 'brb-mood-${now.millisecondsSinceEpoch}',
    );
  }

  Future<void> startHeadsUp({
    required String coupleId,
    required String uid,
    required String displayName,
    required String emoji,
    required String label,
    required DateTime eta,
    String? note,
    bool isExtend = false,
    DateTime? partnerEtaAt,
    DateTime? partnerUpdatedAt,
  }) async {
    final now = DateTime.now();
    final nextDue = computeSafeNextNudgeDueAt(
      myCandidate: eta.add(const Duration(minutes: 5)),
      partnerEtaAt: partnerEtaAt,
      partnerUpdatedAt: partnerUpdatedAt,
    );
    final etaText = formatClock(eta);
    final cleanNote = (note != null && note.trim().isNotEmpty)
        ? KabarIconMapper.cleanUiText(note.trim())
        : null;
    final eventText = cleanNote != null
        ? '$label s/d $etaText · $cleanNote'
        : '$label s/d $etaText';

    final coupleRef = _firestore.collection('couples').doc(coupleId);
    final eventRef = coupleRef.collection('events').doc();
    final batch = _firestore.batch();

    batch.update(coupleRef, {
      'members.$uid.displayName': displayName,
      'members.$uid.mode': 'heads_up',
      'members.$uid.statusEmoji': emoji,
      'members.$uid.statusLabel': label,
      'members.$uid.statusNote': cleanNote,
      'members.$uid.etaAt': Timestamp.fromDate(eta),
      'members.$uid.lastCheckInAt': FieldValue.serverTimestamp(),
      'members.$uid.nudgeLevel': 0,
      'members.$uid.nudgeReason': null,
      if (isExtend) 'members.$uid.extendedCount': FieldValue.increment(1),
      'pet.mood': 'calm',
      'pet.vitality': 88,
      'pet.totalCheckIns': FieldValue.increment(1),
      'pet.lastInteractionAt': FieldValue.serverTimestamp(),
      'nextNudgeDueAt': Timestamp.fromDate(nextDue),
    });

    batch.set(eventRef, {
      'actorUid': uid,
      'actorName': displayName,
      'type': isExtend ? 'extend' : 'heads_up',
      'emoji': emoji,
      'text': eventText,
      'etaAt': Timestamp.fromDate(eta),
      'dateKey': todayDateKey(now),
      'expiresAt': Timestamp.fromDate(now.add(const Duration(days: 7))),
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    final pushEmoji = KabarIconMapper.pushEmojiFor(emoji);
    final pushBody = cleanNote != null
        ? '$label ($cleanNote), kabar lagi sekitar jam $etaText ya.'
        : '$label, kabar lagi sekitar jam $etaText ya.';
    await _notifyPartner(
      coupleId: coupleId,
      title: isExtend
          ? '$displayName perpanjang waktu'
          : '$displayName $pushEmoji',
      body: pushBody,
      action: 'home',
      tag: 'brb-busy-${now.millisecondsSinceEpoch}',
    );
  }

  Future<void> sendQuickReply({
    required String coupleId,
    required String uid,
    required String displayName,
    required String replyText,
    required String pushEmoji,
    DateTime? partnerEtaAt,
    DateTime? partnerUpdatedAt,
  }) async {
    final now = DateTime.now();
    final nextDue = computeSafeNextNudgeDueAt(
      myCandidate: now.add(const Duration(hours: 2)),
      partnerEtaAt: partnerEtaAt,
      partnerUpdatedAt: partnerUpdatedAt,
    );
    final coupleRef = _firestore.collection('couples').doc(coupleId);
    final eventRef = coupleRef.collection('events').doc();
    final batch = _firestore.batch();

    // Also counts as a real check-in so idle nudge timer resets cleanly
    batch.update(coupleRef, {
      'members.$uid.lastCheckInAt': FieldValue.serverTimestamp(),
      'members.$uid.nudgeLevel': 0,
      'members.$uid.nudgeReason': null,
      'pet.mood': 'happy',
      'pet.vitality': 95,
      'pet.totalCheckIns': FieldValue.increment(1),
      'pet.lastInteractionAt': FieldValue.serverTimestamp(),
      'nextNudgeDueAt': Timestamp.fromDate(nextDue),
    });

    batch.set(eventRef, {
      'actorUid': uid,
      'actorName': displayName,
      'type': 'quick_reply',
      'emoji': 'reply',
      'text': 'Balas: $replyText',
      'etaAt': null,
      'dateKey': todayDateKey(now),
      'expiresAt': Timestamp.fromDate(now.add(const Duration(days: 7))),
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    await _notifyPartner(
      coupleId: coupleId,
      title: '$displayName balas kabarmu',
      body: '$replyText $pushEmoji',
      action: 'home',
      tag: 'brb-reply-${now.millisecondsSinceEpoch}',
    );
  }

  Future<void> requestPartnerCheckIn({
    required String coupleId,
    required String uid,
    required String displayName,
    required String partnerName,
  }) async {
    final now = DateTime.now();
    final coupleRef = _firestore.collection('couples').doc(coupleId);
    final eventRef = coupleRef.collection('events').doc();
    final batch = _firestore.batch();

    batch.update(coupleRef, {
      'members.$uid.lastRequestAt': FieldValue.serverTimestamp(),
      'pet.mood': 'lonely',
      'pet.lastInteractionAt': FieldValue.serverTimestamp(),
    });

    batch.set(eventRef, {
      'actorUid': uid,
      'actorName': displayName,
      'type': 'request_checkin',
      'emoji': 'heart',
      'text': 'Menyapa $partnerName',
      'etaAt': null,
      'dateKey': todayDateKey(now),
      'expiresAt': Timestamp.fromDate(now.add(const Duration(days: 7))),
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    await _notifyPartner(
      coupleId: coupleId,
      title: '$displayName nyapa kamu',
      body: 'Kalau lagi sempat, kirim kabar bentar ya.',
      action: 'extend',
      tag: 'brb-sapa-${now.millisecondsSinceEpoch}',
    );
  }

  Future<void> saveCustomPresets({
    required String uid,
    required List<PingPreset> pings,
    required List<HeadsUpPreset> headsUp,
  }) async {
    if (!isFirebaseReady) return;
    await _firestore.collection('users').doc(uid).set(
      {
        'customPresets': {
          'pings': pings.map((p) => p.toJson()).toList(),
          'headsUp': headsUp.map((h) => h.toJson()).toList(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  /// Saves preferences to `users/{uid}` AND denormalizes lightweight nudge settings
  /// onto `couples/{coupleId}.members.{uid}.nudgePrefs` so Cron can skip sleeping/paused
  /// members without extra Firestore reads, and partner can see calm sleep/pause badges.
  Future<void> saveNudgePreferences({
    required String uid,
    required UserNudgePreferences prefs,
    String? coupleId,
  }) async {
    if (!isFirebaseReady) return;
    final tzOffsetMinutes = DateTime.now().timeZoneOffset.inMinutes;
    final quietHoursPayload = {
      'enabled': prefs.quietHoursEnabled,
      'start': prefs.quietStart,
      'end': prefs.quietEnd,
      'timezoneOffsetMinutes': tzOffsetMinutes,
    };
    final pausedTs =
        prefs.pausedUntil != null ? Timestamp.fromDate(prefs.pausedUntil!) : null;

    final batch = _firestore.batch();
    batch.set(
      _firestore.collection('users').doc(uid),
      {
        'quietHours': quietHoursPayload,
        'nudgeSettings': {
          'pausedUntil': pausedTs,
          'idleNudgeEnabled': prefs.idleNudgeEnabled,
          'idleNudgeHours': prefs.idleNudgeHours,
          'intensity': prefs.intensity.toWire(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    if (coupleId != null && coupleId.isNotEmpty) {
      final nextDue = prefs.pausedUntil != null &&
              prefs.pausedUntil!.isAfter(DateTime.now())
          ? prefs.pausedUntil!
          : DateTime.now().add(const Duration(minutes: 5));
      batch.update(_firestore.collection('couples').doc(coupleId), {
        'members.$uid.nudgePrefs': {
          'pausedUntil': pausedTs,
          'idleNudgeEnabled': prefs.idleNudgeEnabled,
          'idleNudgeHours': prefs.idleNudgeHours,
          'intensity': prefs.intensity.toWire(),
          'quietHours': quietHoursPayload,
        },
        'nextNudgeDueAt': Timestamp.fromDate(nextDue),
      });
    }

    await batch.commit();
  }

  Future<void> updateDisplayName({
    required String uid,
    required String coupleId,
    required String displayName,
  }) async {
    final clean = displayName.trim();
    if (!isFirebaseReady || clean.isEmpty) return;

    final batch = _firestore.batch();
    batch.set(
      _firestore.collection('users').doc(uid),
      {'displayName': clean, 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
    batch.update(_firestore.collection('couples').doc(coupleId), {
      'members.$uid.displayName': clean,
    });
    await batch.commit();
  }

  Future<void> updatePetName({
    required String coupleId,
    required String petName,
  }) async {
    final clean = petName.trim();
    if (!isFirebaseReady || clean.isEmpty) return;
    await _firestore.collection('couples').doc(coupleId).update({
      'pet.name': clean,
    });
  }

  /// Lightweight fire-and-forget DNS + TLS + Worker isolate warm-up
  /// so the first check-in or Polaroid upload avoids cold connection setup.
  Future<void> prewarmWorker() async {
    if (!AppConfig.hasWorkerUrl) return;
    try {
      final uri = Uri.parse('${AppConfig.workerBaseUrl.trim()}/health');
      await _httpClient.get(uri).timeout(const Duration(seconds: 4));
    } catch (_) {
      // Best-effort warm-up only
    }
  }

  Future<void> _notifyPartner({
    required String coupleId,
    required String title,
    required String body,
    required String action,
    required String tag,
  }) async {
    if (!AppConfig.hasWorkerUrl) return;
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      final idToken = await user.getIdToken();
      if (idToken == null || idToken.isEmpty) return;

      final uri = Uri.parse('${AppConfig.workerBaseUrl.trim()}/api/notify');
      final response = await _httpClient
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: jsonEncode({
              'coupleId': coupleId,
              'title': title,
              'body': body,
              'action': action,
              'tag': tag,
            }),
          )
          .timeout(const Duration(seconds: 8));

      if (kDebugMode && response.statusCode >= 400) {
        debugPrint('Worker /api/notify failed (${response.statusCode})');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Worker /api/notify error: $e');
      }
    }
  }
}

final coupleSyncRepositoryProvider = Provider<CoupleSyncRepository>((ref) {
  final repo = CoupleSyncRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final userProfileProvider =
    StreamProvider.autoDispose.family<UserProfileData?, String>((ref, uid) {
  return ref.watch(coupleSyncRepositoryProvider).watchUserProfile(uid);
});

final liveCoupleProvider = StreamProvider.autoDispose
    .family<LiveCoupleSnapshot?, ({String coupleId, String uid})>((ref, args) {
  return ref
      .watch(coupleSyncRepositoryProvider)
      .watchCouple(coupleId: args.coupleId, myUid: args.uid);
});

final todayEventsProvider = StreamProvider.autoDispose
    .family<List<JournalEvent>, ({String coupleId, String uid})>((ref, args) {
  return ref
      .watch(coupleSyncRepositoryProvider)
      .watchTodayEvents(coupleId: args.coupleId, myUid: args.uid);
});
