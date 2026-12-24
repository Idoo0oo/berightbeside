import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';

enum NudgeIntensity {
  gentle,
  normal,
  firm;

  String toWire() => switch (this) {
        NudgeIntensity.gentle => 'gentle',
        NudgeIntensity.normal => 'normal',
        NudgeIntensity.firm => 'firm',
      };

  static NudgeIntensity fromWire(String? raw) => switch (raw) {
        'gentle' => NudgeIntensity.gentle,
        'firm' => NudgeIntensity.firm,
        _ => NudgeIntensity.normal,
      };
}

class PingPreset {
  const PingPreset({
    required this.id,
    required this.emoji,
    required this.label,
    this.isWarmHighlight = false,
  });

  final String id;

  /// Semantic icon key (e.g. 'wave', 'food') or legacy emoji string.
  /// Rendered as crisp vector icon in UI; converted to emoji only in push notifications.
  final String emoji;
  final String label;
  final bool isWarmHighlight;

  Map<String, dynamic> toJson() => {
        'id': id,
        'emoji': emoji,
        'label': label,
        'isWarmHighlight': isWarmHighlight,
      };

  factory PingPreset.fromJson(Map<String, dynamic> json) => PingPreset(
        id: json['id'] as String? ?? '',
        emoji: json['emoji'] as String? ?? 'wave',
        label: json['label'] as String? ?? '',
        isWarmHighlight: json['isWarmHighlight'] as bool? ?? false,
      );
}

class HeadsUpPreset {
  const HeadsUpPreset({
    required this.id,
    required this.emoji,
    required this.label,
    required this.defaultMinutes,
  });

  final String id;
  final String emoji;
  final String label;
  final int defaultMinutes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'emoji': emoji,
        'label': label,
        'defaultMinutes': defaultMinutes,
      };

  factory HeadsUpPreset.fromJson(Map<String, dynamic> json) => HeadsUpPreset(
        id: json['id'] as String? ?? '',
        emoji: json['emoji'] as String? ?? 'code',
        label: json['label'] as String? ?? '',
        defaultMinutes: json['defaultMinutes'] as int? ?? 120,
      );
}

class JournalEvent {
  const JournalEvent({
    required this.id,
    required this.actorLabel,
    required this.emoji,
    required this.text,
    required this.timestampLabel,
  });

  final String id;
  final String actorLabel;
  final String emoji;
  final String text;
  final String timestampLabel;
}

class ActiveHeadsUp {
  const ActiveHeadsUp({
    required this.emoji,
    required this.label,
    required this.eta,
    this.note,
  });

  final String emoji;
  final String label;
  final DateTime eta;
  final String? note;

  bool isOverdue(DateTime now) => now.isAfter(eta);
}

class PartnerStatus {
  const PartnerStatus({
    required this.partnerName,
    required this.emoji,
    required this.statusLabel,
    required this.updatedAgoLabel,
    this.etaLabel,
    this.etaAt,
    this.updatedAt,
    this.note,
    this.partnerCalmBadge,
    this.lastReplySent,
  });

  final String partnerName;
  final String emoji;
  final String statusLabel;
  final String updatedAgoLabel;
  final String? etaLabel;
  final DateTime? etaAt;
  final DateTime? updatedAt;
  final String? note;
  final String? partnerCalmBadge;
  final String? lastReplySent;

  static String _hhmm(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String _formatDurationCompact(Duration d) {
    final totalMinutes = d.inMinutes.abs();
    if (totalMinutes < 1) return 'baru lewat';
    if (totalMinutes < 60) return '$totalMinutes mnt';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (mins == 0) return '$hours jam';
    return '$hours jam $mins mnt';
  }

  bool isEtaOverdue(DateTime now) => etaAt != null && now.isAfter(etaAt!);

  String? formattedEtaBadge(DateTime now) {
    final target = etaAt;
    if (target == null) return etaLabel;
    if (now.isAfter(target)) {
      final overdue = now.difference(target);
      if (overdue.inMinutes < 1) return 'baru lewat';
      return 'lewat ${_formatDurationCompact(overdue)}';
    }
    return 's/d ${_hhmm(target)}';
  }

  String? formattedEtaSubtext(DateTime now) {
    final target = etaAt;
    if (target == null) return null;
    if (now.isAfter(target)) {
      return 'Janji awal s/d ${_hhmm(target)}';
    }
    final remaining = target.difference(now);
    if (remaining.inHours >= 12) return null;
    if (remaining.inMinutes < 1) return 'Sebentar lagi selesai';
    return '±${_formatDurationCompact(remaining)} lagi';
  }

  String formattedUpdatedStamp(DateTime now) {
    final ts = updatedAt;
    if (ts == null) return updatedAgoLabel;
    final sameDay =
        ts.year == now.year && ts.month == now.month && ts.day == now.day;
    if (sameDay) return _hhmm(ts);

    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final isYesterday = ts.year == yesterday.year &&
        ts.month == yesterday.month &&
        ts.day == yesterday.day;
    if (isYesterday) return 'Kemarin · ${_hhmm(ts)}';

    return '${ts.day}/${ts.month} · ${_hhmm(ts)}';
  }

  PartnerStatus copyWith({
    String? emoji,
    String? statusLabel,
    String? updatedAgoLabel,
    String? etaLabel,
    DateTime? etaAt,
    DateTime? updatedAt,
    String? note,
    String? partnerCalmBadge,
    String? lastReplySent,
  }) {
    return PartnerStatus(
      partnerName: partnerName,
      emoji: emoji ?? this.emoji,
      statusLabel: statusLabel ?? this.statusLabel,
      updatedAgoLabel: updatedAgoLabel ?? this.updatedAgoLabel,
      etaLabel: etaLabel ?? this.etaLabel,
      etaAt: etaAt ?? this.etaAt,
      updatedAt: updatedAt ?? this.updatedAt,
      note: note ?? this.note,
      partnerCalmBadge: partnerCalmBadge ?? this.partnerCalmBadge,
      lastReplySent: lastReplySent ?? this.lastReplySent,
    );
  }
}

class UserNudgePreferences {
  const UserNudgePreferences({
    this.quietHoursEnabled = true,
    this.quietStart = '23:00',
    this.quietEnd = '07:30',
    this.idleNudgeEnabled = true,
    this.idleNudgeHours = 4,
    this.intensity = NudgeIntensity.normal,
    this.pausedUntil,
  });

  final bool quietHoursEnabled;
  final String quietStart;
  final String quietEnd;
  final bool idleNudgeEnabled;
  final int idleNudgeHours;
  final NudgeIntensity intensity;
  final DateTime? pausedUntil;

  bool get isPausedNow =>
      pausedUntil != null && pausedUntil!.isAfter(DateTime.now());

  UserNudgePreferences copyWith({
    bool? quietHoursEnabled,
    String? quietStart,
    String? quietEnd,
    bool? idleNudgeEnabled,
    int? idleNudgeHours,
    NudgeIntensity? intensity,
    DateTime? pausedUntil,
    bool clearPause = false,
  }) {
    return UserNudgePreferences(
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStart: quietStart ?? this.quietStart,
      quietEnd: quietEnd ?? this.quietEnd,
      idleNudgeEnabled: idleNudgeEnabled ?? this.idleNudgeEnabled,
      idleNudgeHours: idleNudgeHours ?? this.idleNudgeHours,
      intensity: intensity ?? this.intensity,
      pausedUntil: clearPause ? null : (pausedUntil ?? this.pausedUntil),
    );
  }
}

class HomeState {
  const HomeState({
    required this.partnerStatus,
    required this.pingPresets,
    required this.headsUpPresets,
    required this.todayEvents,
    required this.petMood,
    required this.petSpeech,
    this.petName = 'Mochi',
    this.petPoseOverride,
    this.petVitality = 80,
    this.totalCheckIns = 0,
    this.myHeadsUp,
    this.latestPhoto,
    this.justSentPingId,
    this.lastNeedCheckInAt,
    this.syncErrorMessage,
  });

  final PartnerStatus partnerStatus;
  final List<PingPreset> pingPresets;
  final List<HeadsUpPreset> headsUpPresets;
  final List<JournalEvent> todayEvents;
  final PetMood petMood;
  final String petSpeech;
  final String petName;
  final MochiPose? petPoseOverride;
  final int petVitality;
  final int totalCheckIns;
  final ActiveHeadsUp? myHeadsUp;
  final PolaroidPhoto? latestPhoto;
  final String? justSentPingId;
  final DateTime? lastNeedCheckInAt;
  final String? syncErrorMessage;

  PetStage get petStage => petStageFromCheckIns(totalCheckIns);

  HomeState copyWith({
    PartnerStatus? partnerStatus,
    List<PingPreset>? pingPresets,
    List<HeadsUpPreset>? headsUpPresets,
    List<JournalEvent>? todayEvents,
    PetMood? petMood,
    String? petSpeech,
    String? petName,
    MochiPose? petPoseOverride,
    bool clearPetPoseOverride = false,
    int? petVitality,
    int? totalCheckIns,
    ActiveHeadsUp? myHeadsUp,
    bool clearMyHeadsUp = false,
    PolaroidPhoto? latestPhoto,
    bool clearLatestPhoto = false,
    String? justSentPingId,
    bool clearJustSent = false,
    DateTime? lastNeedCheckInAt,
    String? syncErrorMessage,
    bool clearSyncError = false,
  }) {
    return HomeState(
      partnerStatus: partnerStatus ?? this.partnerStatus,
      pingPresets: pingPresets ?? this.pingPresets,
      headsUpPresets: headsUpPresets ?? this.headsUpPresets,
      todayEvents: todayEvents ?? this.todayEvents,
      petMood: petMood ?? this.petMood,
      petSpeech: petSpeech ?? this.petSpeech,
      petName: petName ?? this.petName,
      petPoseOverride: clearPetPoseOverride
          ? null
          : (petPoseOverride ?? this.petPoseOverride),
      petVitality: petVitality ?? this.petVitality,
      totalCheckIns: totalCheckIns ?? this.totalCheckIns,
      myHeadsUp: clearMyHeadsUp ? null : (myHeadsUp ?? this.myHeadsUp),
      latestPhoto:
          clearLatestPhoto ? null : (latestPhoto ?? this.latestPhoto),
      justSentPingId:
          clearJustSent ? null : (justSentPingId ?? this.justSentPingId),
      lastNeedCheckInAt: lastNeedCheckInAt ?? this.lastNeedCheckInAt,
      syncErrorMessage: clearSyncError
          ? null
          : (syncErrorMessage ?? this.syncErrorMessage),
    );
  }
}

const List<PingPreset> defaultPingPresets = [
  PingPreset(id: 'alive', emoji: 'wave', label: 'Masih idup'),
  PingPreset(id: 'eat', emoji: 'food', label: 'Lagi makan'),
  PingPreset(id: 'road', emoji: 'road', label: 'Lagi jalan'),
  PingPreset(id: 'tired', emoji: 'tired', label: 'Capek dikit'),
  PingPreset(
    id: 'miss',
    emoji: 'heart',
    label: 'Kepikiran kamu',
    isWarmHighlight: true,
  ),
];

const List<HeadsUpPreset> defaultHeadsUpPresets = [
  HeadsUpPreset(
    id: 'coding',
    emoji: 'code',
    label: 'Fokus ngoding',
    defaultMinutes: 120,
  ),
  HeadsUpPreset(
    id: 'work',
    emoji: 'work',
    label: 'Lagi kerja/meeting',
    defaultMinutes: 90,
  ),
  HeadsUpPreset(
    id: 'friends',
    emoji: 'coffee',
    label: 'Nongkrong sama temen',
    defaultMinutes: 180,
  ),
  HeadsUpPreset(
    id: 'game',
    emoji: 'game',
    label: 'Main bentar',
    defaultMinutes: 60,
  ),
  HeadsUpPreset(
    id: 'rest',
    emoji: 'rest',
    label: 'Istirahat dulu',
    defaultMinutes: 60,
  ),
];
