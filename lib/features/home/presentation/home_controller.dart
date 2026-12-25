import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/features/home/data/couple_sync_repository.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _customPingsKey = 'kabar_custom_pings_v1';
const String _customHeadsUpKey = 'kabar_custom_headsup_v1';

class ActiveCoupleContext {
  const ActiveCoupleContext({
    required this.coupleId,
    required this.uid,
    required this.displayName,
  });

  final String coupleId;
  final String uid;
  final String displayName;
}

class HomeController extends Notifier<HomeState> {
  Timer? _sentResetTimer;
  ActiveCoupleContext? _liveContext;
  bool _hasCloudPresets = false;

  @override
  HomeState build() {
    ref.onDispose(() => _sentResetTimer?.cancel());
    final isPreviewOffline = Firebase.apps.isEmpty;
    if (isPreviewOffline) {
      _loadLocalCustomPresets();
      return const HomeState(
        partnerStatus: PartnerStatus(
          partnerName: 'Dia',
          emoji: 'code',
          statusLabel: 'Fokus ngoding',
          updatedAgoLabel: '14:00',
          etaLabel: 's/d 17:00',
        ),
        pingPresets: defaultPingPresets,
        headsUpPresets: defaultHeadsUpPresets,
        todayEvents: [
          JournalEvent(
            id: 'seed-1',
            actorLabel: 'Dia',
            emoji: 'code',
            text: 'Fokus ngoding s/d 17:00',
            timestampLabel: '14:00',
          ),
          JournalEvent(
            id: 'seed-2',
            actorLabel: 'Kamu',
            emoji: 'food',
            text: 'Lagi makan siang',
            timestampLabel: '12:15',
          ),
          JournalEvent(
            id: 'seed-3',
            actorLabel: 'Dia',
            emoji: 'wave',
            text: 'Udah nyampe dengan aman',
            timestampLabel: '09:30',
          ),
        ],
        petMood: PetMood.calm,
        petSpeech: 'Lagi nemenin fokus.',
        petName: 'Mochi',
        petVitality: 84,
        totalCheckIns: 12,
      );
    }

    // Live Firebase session starts clean (no fake seed data flash)
    return const HomeState(
      partnerStatus: PartnerStatus(
        partnerName: 'Pasangan',
        emoji: 'heart',
        statusLabel: 'Memuat kabar...',
        updatedAgoLabel: '--:--',
      ),
      pingPresets: defaultPingPresets,
      headsUpPresets: defaultHeadsUpPresets,
      todayEvents: [],
      petMood: PetMood.happy,
      petSpeech: 'Aman. Kalian akur.',
      petName: 'Mochi',
      petVitality: 80,
      totalCheckIns: 0,
    );
  }

  void bindLiveContext(ActiveCoupleContext? context) {
    _liveContext = context;
  }

  void clearSyncError() {
    if (state.syncErrorMessage != null) {
      state = state.copyWith(clearSyncError: true);
    }
  }

  void applyCloudPresets({
    List<PingPreset>? pings,
    List<HeadsUpPreset>? headsUp,
  }) {
    _hasCloudPresets = true;
    if (pings == null && headsUp == null) return;
    state = state.copyWith(
      pingPresets: (pings != null && pings.isNotEmpty) ? pings : null,
      headsUpPresets: (headsUp != null && headsUp.isNotEmpty) ? headsUp : null,
    );
  }

  void applyLiveCoupleSnapshot(LiveCoupleSnapshot snapshot) {
    final moodOrNameChanged =
        state.petMood != snapshot.petMood || state.petName != snapshot.petName;
    final preservedReply = snapshot.partnerStatus.updatedAt ==
            state.partnerStatus.updatedAt
        ? state.partnerStatus.lastReplySent
        : null;
    state = state.copyWith(
      partnerStatus: snapshot.partnerStatus.copyWith(
        lastReplySent: preservedReply,
      ),
      petMood: snapshot.petMood,
      petSpeech: moodOrNameChanged ? snapshot.petSpeech : null,
      petName: snapshot.petName,
      petVitality: snapshot.petVitality,
      totalCheckIns: snapshot.totalCheckIns,
      myHeadsUp: snapshot.myHeadsUp,
      clearMyHeadsUp: snapshot.myHeadsUp == null,
      latestPhoto: snapshot.latestPhoto,
      clearLatestPhoto: snapshot.latestPhoto == null,
      lastNeedCheckInAt: snapshot.myLastRequestAt,
    );
  }

  void setLatestPhoto(PolaroidPhoto photo) {
    state = state.copyWith(
      latestPhoto: photo,
      petMood: PetMood.happy,
      petVitality: 94,
      petSpeech: 'Foto baru udah terkirim.',
    );
  }

  void applyLiveTodayEvents(List<JournalEvent> events) {
    state = state.copyWith(todayEvents: events);
  }

  Future<void> _loadLocalCustomPresets() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _hasCloudPresets) return;
      final rawPings = prefs.getString(_customPingsKey);
      final rawHeadsUp = prefs.getString(_customHeadsUpKey);

      List<PingPreset>? loadedPings;
      if (rawPings != null) {
        final decoded = jsonDecode(rawPings) as List<dynamic>;
        loadedPings = decoded
            .whereType<Map<String, dynamic>>()
            .map(PingPreset.fromJson)
            .where((e) => e.label.trim().isNotEmpty)
            .toList();
      }

      List<HeadsUpPreset>? loadedHeadsUp;
      if (rawHeadsUp != null) {
        final decoded = jsonDecode(rawHeadsUp) as List<dynamic>;
        loadedHeadsUp = decoded
            .whereType<Map<String, dynamic>>()
            .map(HeadsUpPreset.fromJson)
            .where((e) => e.label.trim().isNotEmpty)
            .toList();
      }

      if (!ref.mounted || _hasCloudPresets) return;
      if (loadedPings != null || loadedHeadsUp != null) {
        state = state.copyWith(
          pingPresets: (loadedPings != null && loadedPings.isNotEmpty)
              ? loadedPings
              : null,
          headsUpPresets: (loadedHeadsUp != null && loadedHeadsUp.isNotEmpty)
              ? loadedHeadsUp
              : null,
        );
      }
    } catch (_) {
      // Ignore malformed local cache gracefully
    }
  }

  void _reportSyncError(String message) {
    if (!ref.mounted) return;
    state = state.copyWith(syncErrorMessage: message, clearJustSent: true);
  }

  void sendOneTapPing(PingPreset preset) {
    final nowLabel = CoupleSyncRepository.formatClock(DateTime.now());
    final event = JournalEvent(
      id: 'evt-${DateTime.now().microsecondsSinceEpoch}',
      actorLabel: 'Kamu',
      emoji: preset.emoji,
      text: preset.label,
      timestampLabel: nowLabel,
    );

    state = state.copyWith(
      todayEvents: [event, ...state.todayEvents].take(5).toList(),
      justSentPingId: preset.id,
      petMood: PetMood.happy,
      petVitality: 92,
      totalCheckIns: state.totalCheckIns + 1,
      petSpeech: 'Udah terkirim.',
      clearMyHeadsUp: true,
      clearSyncError: true,
    );

    _sentResetTimer?.cancel();
    _sentResetTimer = Timer(const Duration(milliseconds: 1400), () {
      if (ref.mounted) {
        state = state.copyWith(clearJustSent: true);
      }
    });

    final ctx = _liveContext;
    if (ctx != null) {
      unawaited(
        ref
            .read(coupleSyncRepositoryProvider)
            .sendPing(
              coupleId: ctx.coupleId,
              uid: ctx.uid,
              displayName: ctx.displayName,
              preset: preset,
              partnerEtaAt: state.partnerStatus.etaAt,
              partnerUpdatedAt: state.partnerStatus.updatedAt,
            )
            .catchError((_) {
          _reportSyncError('Koneksi lagi putus. Kabar belum terkirim, coba lagi ya.');
        }),
      );
    }
  }

  void startHeadsUp({
    required String emoji,
    required String label,
    required DateTime eta,
    String? note,
    bool isExtend = false,
  }) {
    final etaText = CoupleSyncRepository.formatClock(eta);
    final nowLabel = CoupleSyncRepository.formatClock(DateTime.now());
    final cleanNote =
        (note != null && note.trim().isNotEmpty) ? note.trim() : null;
    final event = JournalEvent(
      id: 'evt-${DateTime.now().microsecondsSinceEpoch}',
      actorLabel: 'Kamu',
      emoji: emoji,
      text: cleanNote != null
          ? '$label s/d $etaText · $cleanNote'
          : '$label s/d $etaText',
      timestampLabel: nowLabel,
    );

    state = state.copyWith(
      myHeadsUp: ActiveHeadsUp(
        emoji: emoji,
        label: label,
        eta: eta,
        note: cleanNote,
      ),
      todayEvents: [event, ...state.todayEvents].take(5).toList(),
      petMood: PetMood.calm,
      petVitality: 88,
      totalCheckIns: state.totalCheckIns + 1,
      petSpeech: 'Oke, status sibuk aktif sampai $etaText.',
      clearSyncError: true,
    );

    final ctx = _liveContext;
    if (ctx != null) {
      unawaited(
        ref
            .read(coupleSyncRepositoryProvider)
            .startHeadsUp(
              coupleId: ctx.coupleId,
              uid: ctx.uid,
              displayName: ctx.displayName,
              emoji: emoji,
              label: label,
              eta: eta,
              note: cleanNote,
              isExtend: isExtend,
              partnerEtaAt: state.partnerStatus.etaAt,
              partnerUpdatedAt: state.partnerStatus.updatedAt,
            )
            .catchError((_) {
          _reportSyncError('Koneksi lagi putus. Status sibuk belum tersimpan.');
        }),
      );
    }
  }

  void extendHeadsUp(Duration extra) {
    final current = state.myHeadsUp;
    final baseTime =
        (current != null && current.eta.isAfter(DateTime.now()))
            ? current.eta
            : DateTime.now();
    final nextEta = baseTime.add(extra);
    final label = current?.label ?? 'Masih fokus';
    final emoji = current?.emoji ?? 'code';

    startHeadsUp(
      emoji: emoji,
      label: label,
      eta: nextEta,
      note: current?.note,
      isExtend: true,
    );
  }

  void finishHeadsUpSafe() {
    sendOneTapPing(
      const PingPreset(id: 'done', emoji: 'wave', label: 'Udah kelar, aku aman!'),
    );
  }

  void sendQuickReply(String replyText, {String pushEmoji = '🤍'}) {
    final nowLabel = CoupleSyncRepository.formatClock(DateTime.now());
    final event = JournalEvent(
      id: 'evt-${DateTime.now().microsecondsSinceEpoch}',
      actorLabel: 'Kamu',
      emoji: 'reply',
      text: 'Balas: $replyText',
      timestampLabel: nowLabel,
    );

    state = state.copyWith(
      partnerStatus: state.partnerStatus.copyWith(lastReplySent: replyText),
      todayEvents: [event, ...state.todayEvents].take(5).toList(),
      petMood: PetMood.happy,
      petVitality: 95,
      totalCheckIns: state.totalCheckIns + 1,
      petSpeech: 'Balasan udah terkirim.',
      clearSyncError: true,
    );

    final ctx = _liveContext;
    if (ctx != null) {
      unawaited(
        ref
            .read(coupleSyncRepositoryProvider)
            .sendQuickReply(
              coupleId: ctx.coupleId,
              uid: ctx.uid,
              displayName: ctx.displayName,
              replyText: replyText,
              pushEmoji: pushEmoji,
              partnerEtaAt: state.partnerStatus.etaAt,
              partnerUpdatedAt: state.partnerStatus.updatedAt,
            )
            .catchError((_) {
          _reportSyncError('Koneksi lagi putus. Balasan belum terkirim.');
        }),
      );
    }
  }

  bool requestPartnerCheckIn() {
    final now = DateTime.now();
    final last = state.lastNeedCheckInAt;
    if (last != null && now.difference(last) < const Duration(minutes: 15)) {
      return false;
    }

    final event = JournalEvent(
      id: 'evt-${now.microsecondsSinceEpoch}',
      actorLabel: 'Kamu',
      emoji: 'heart',
      text: 'Menyapa ${state.partnerStatus.partnerName}',
      timestampLabel: CoupleSyncRepository.formatClock(now),
    );

    state = state.copyWith(
      lastNeedCheckInAt: now,
      todayEvents: [event, ...state.todayEvents].take(5).toList(),
      petMood: PetMood.lonely,
      petSpeech: 'Udah disapa ya.',
      clearSyncError: true,
    );

    final ctx = _liveContext;
    if (ctx != null) {
      unawaited(
        ref
            .read(coupleSyncRepositoryProvider)
            .requestPartnerCheckIn(
              coupleId: ctx.coupleId,
              uid: ctx.uid,
              displayName: ctx.displayName,
              partnerName: state.partnerStatus.partnerName,
            )
            .catchError((_) {
          _reportSyncError('Koneksi lagi putus. Sapaan belum terkirim.');
        }),
      );
    }
    return true;
  }

  int _tapPoseIndex = 0;

  void petMochiCat() {
    const replies = [
      'Hm? Ada apa?',
      'Minum dulu gih.',
      'Udah makan belum?',
      'Kalian lucu.',
      'Lagi santai nih.',
      'Jangan lupa istirahat.',
    ];
    const poses = MochiPose.values;
    _tapPoseIndex = (_tapPoseIndex + 1) % poses.length;
    final nextPose = poses[_tapPoseIndex];
    final nextSpeech = replies[_tapPoseIndex % replies.length];
    state = state.copyWith(
      petSpeech: nextSpeech,
      petPoseOverride: nextPose,
    );
  }

  Future<void> renamePet(String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    state = state.copyWith(petName: clean);
    final ctx = _liveContext;
    if (ctx != null) {
      try {
        await ref.read(coupleSyncRepositoryProvider).updatePetName(
              coupleId: ctx.coupleId,
              petName: clean,
            );
      } catch (_) {
        _reportSyncError('Belum berhasil ganti nama. Coba lagi ya.');
      }
    }
  }

  void sendMoodCheckIn({
    required String moodLabel,
    required String defaultPushBody,
    String? note,
  }) {
    final now = DateTime.now();
    final cleanMood = KabarIconMapper.cleanUiText(moodLabel);
    final cleanNote = (note != null && note.trim().isNotEmpty)
        ? KabarIconMapper.cleanUiText(note.trim())
        : null;

    final event = JournalEvent(
      id: 'evt-${now.microsecondsSinceEpoch}',
      actorLabel: 'Kamu',
      emoji: 'need',
      text: cleanNote != null ? '$cleanMood: $cleanNote' : cleanMood,
      timestampLabel: CoupleSyncRepository.formatClock(now),
    );

    state = state.copyWith(
      clearMyHeadsUp: true,
      todayEvents: [event, ...state.todayEvents].take(5).toList(),
      petMood: PetMood.lonely,
      petSpeech: 'Udah disampein ya.',
      clearSyncError: true,
    );

    final ctx = _liveContext;
    if (ctx != null) {
      unawaited(
        ref
            .read(coupleSyncRepositoryProvider)
            .sendMoodCheckIn(
              coupleId: ctx.coupleId,
              uid: ctx.uid,
              displayName: ctx.displayName,
              moodLabel: cleanMood,
              defaultPushBody: defaultPushBody,
              note: cleanNote,
              partnerEtaAt: state.partnerStatus.etaAt,
              partnerUpdatedAt: state.partnerStatus.updatedAt,
            )
            .catchError((_) {
          _reportSyncError('Koneksi lagi putus. Kabar belum terkirim, coba lagi ya.');
        }),
      );
    }
  }

  Future<void> addPingPreset({
    required String iconKey,
    required String label,
    int maxCount = 8,
  }) async {
    final cap = maxCount.clamp(8, 12);
    if (state.pingPresets.length >= cap) return;
    final next = [
      ...state.pingPresets,
      PingPreset(
        id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
        emoji: iconKey.trim().isEmpty ? 'spark' : iconKey.trim(),
        label: label.trim(),
      ),
    ];
    state = state.copyWith(pingPresets: next);
    await _persistPresets(pings: next, headsUp: state.headsUpPresets);
  }

  Future<void> removePingPreset(String id) async {
    if (state.pingPresets.length <= 2) return;
    final next = state.pingPresets.where((p) => p.id != id).toList();
    state = state.copyWith(pingPresets: next);
    await _persistPresets(pings: next, headsUp: state.headsUpPresets);
  }

  Future<void> addHeadsUpPreset({
    required String iconKey,
    required String label,
    int defaultMinutes = 120,
  }) async {
    if (state.headsUpPresets.length >= 6) return;
    final next = [
      ...state.headsUpPresets,
      HeadsUpPreset(
        id: 'hu-${DateTime.now().millisecondsSinceEpoch}',
        emoji: iconKey.trim().isEmpty ? 'code' : iconKey.trim(),
        label: label.trim(),
        defaultMinutes: defaultMinutes,
      ),
    ];
    state = state.copyWith(headsUpPresets: next);
    await _persistPresets(pings: state.pingPresets, headsUp: next);
  }

  Future<void> removeHeadsUpPreset(String id) async {
    if (state.headsUpPresets.length <= 2) return;
    final next = state.headsUpPresets.where((p) => p.id != id).toList();
    state = state.copyWith(headsUpPresets: next);
    await _persistPresets(pings: state.pingPresets, headsUp: next);
  }

  Future<void> _persistPresets({
    required List<PingPreset> pings,
    required List<HeadsUpPreset> headsUp,
  }) async {
    final ctx = _liveContext;
    if (ctx != null) {
      try {
        await ref.read(coupleSyncRepositoryProvider).saveCustomPresets(
              uid: ctx.uid,
              pings: pings,
              headsUp: headsUp,
            );
      } catch (_) {
        _reportSyncError('Belum berhasil nyimpen pilihan. Coba lagi ya.');
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _customPingsKey,
      jsonEncode(pings.map((p) => p.toJson()).toList()),
    );
    await prefs.setString(
      _customHeadsUpKey,
      jsonEncode(headsUp.map((h) => h.toJson()).toList()),
    );
  }
}

final homeControllerProvider = NotifierProvider<HomeController, HomeState>(
  HomeController.new,
);
