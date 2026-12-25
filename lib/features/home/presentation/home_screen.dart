import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/core/utils/boot_metrics.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/features/home/data/couple_sync_repository.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/features/home/presentation/widgets/edit_presets_sheet.dart';
import 'package:kabar/features/home/presentation/widgets/heads_up_sheet.dart';
import 'package:kabar/features/home/presentation/widgets/mood_check_in_sheet.dart';
import 'package:kabar/features/home/presentation/widgets/quick_extend_sheet.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/features/photos/presentation/polaroid_camera_screen.dart';
import 'package:kabar/features/photos/presentation/polaroid_image_box.dart';
import 'package:kabar/features/photos/presentation/polaroid_viewer_sheet.dart';
import 'package:kabar/features/settings/presentation/settings_screen.dart';
import 'package:kabar/shared/widgets/brb_brand_mark.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:material_ui/material_ui.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenValidationGate,
    this.onOpenSettings,
    this.embeddedInShell = false,
    this.isLiveSession = false,
    this.needsPushActivation = false,
    this.hasExtraMenus = false,
    this.uid,
    this.coupleId,
    this.displayName = 'Kamu',
    this.nudgePrefs = const UserNudgePreferences(),
  });

  final VoidCallback onOpenValidationGate;
  final VoidCallback? onOpenSettings;
  final bool embeddedInShell;
  final bool isLiveSession;
  final bool needsPushActivation;
  final bool hasExtraMenus;
  final String? uid;
  final String? coupleId;
  final String displayName;
  final UserNudgePreferences nudgePrefs;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  bool _isEnablingPush = false;
  Timer? _clockTickTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Lightweight 60s tick keeps remaining/overdue ETA and pause state fresh while app stays open
    _clockTickTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() => _now = DateTime.now());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTickTimer?.cancel();
    super.dispose();
  }

  void _openBusySheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const HeadsUpSheet(),
    );
  }

  void _openExtendSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const QuickExtendSheet(),
    );
  }

  void _openEditPresetsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => EditPresetsSheet(
        maxPingPresets: widget.hasExtraMenus ? 12 : 8,
      ),
    );
  }

  void _openMoodSheet(BuildContext context, String partnerName) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => MoodCheckInSheet(partnerName: partnerName),
    );
  }

  Future<void> _openPolaroidCamera() async {
    final sent = await Navigator.of(context).push<PolaroidPhoto?>(
      MaterialPageRoute<PolaroidPhoto?>(
        builder: (_) => PolaroidCameraScreen(
          coupleId: widget.coupleId ?? '',
          displayName: widget.displayName,
          isLiveSession: widget.isLiveSession,
        ),
      ),
    );
    if (sent != null && mounted) {
      setState(() => _now = DateTime.now());
      ref.read(homeControllerProvider.notifier).setLatestPhoto(sent);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto udah terkirim.')),
      );
    }
  }

  void _openPolaroidViewer(BuildContext context, PolaroidPhoto photo) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PolaroidViewerSheet(
        photos: [photo],
        myUid: widget.uid ?? '',
      ),
    );
  }

  void _openSettings(BuildContext context) {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          onOpenValidationGate: widget.onOpenValidationGate,
          uid: widget.uid,
          coupleId: widget.coupleId,
          initialDisplayName: widget.displayName,
          initialNudgePrefs: widget.nudgePrefs,
          isLiveSession: widget.isLiveSession,
        ),
      ),
    );
  }

  void _openQuickReplySheet(BuildContext context, String partnerName) {
    final notifier = ref.read(homeControllerProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sheetCtx.palette.borderStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Balas cepat ke $partnerName',
                style: Theme.of(sheetCtx).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Pilih satu balasan singkat.',
                style: Theme.of(sheetCtx).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ChunkyPaperButton(
                      tone: ChunkyTone.paper,
                      minHeight: 54,
                      onPressed: () {
                        notifier.sendQuickReply('Oke', pushEmoji: '👍');
                        Navigator.of(sheetCtx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Balasan "Oke" terkirim ke $partnerName.'),
                          ),
                        );
                      },
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.thumb_up_alt_rounded, size: 16),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Oke',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChunkyPaperButton(
                      tone: ChunkyTone.sage,
                      minHeight: 54,
                      onPressed: () {
                        notifier.sendQuickReply('Semangat', pushEmoji: '💪');
                        Navigator.of(sheetCtx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Balasan "Semangat" terkirim ke $partnerName.',
                            ),
                          ),
                        );
                      },
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bolt_rounded, size: 16),
                          SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              'Semangat',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ChunkyPaperButton(
                tone: ChunkyTone.blush,
                minHeight: 54,
                onPressed: () {
                  notifier.sendQuickReply('Kangen', pushEmoji: '🤍');
                  Navigator.of(sheetCtx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Balasan "Kangen" terkirim ke $partnerName.'),
                    ),
                  );
                },
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.favorite_rounded, size: 16),
                    SizedBox(width: 6),
                    Text('Kangen'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openGentleNudgeSheet(BuildContext context, String partnerName) {
    final notifier = ref.read(homeControllerProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sheetCtx.palette.borderStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Sapa $partnerName?',
                style: Theme.of(sheetCtx).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Biar $partnerName tahu kamu lagi nunggu kabarnya.',
                style: Theme.of(sheetCtx).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              ChunkyPaperButton(
                tone: ChunkyTone.terracotta,
                isMediumHaptic: true,
                onPressed: () {
                  Navigator.of(sheetCtx).pop();
                  final sent = notifier.requestPartnerCheckIn();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        sent
                            ? 'Udah disapa ya.'
                            : 'Baru aja nyapa nih. Tunggu sebentar dulu ya.',
                      ),
                    ),
                  );
                },
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.waving_hand_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Kirim Sapaan'),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(sheetCtx).pop(),
                child: Text(
                  'Batal',
                  style: TextStyle(
                    color: sheetCtx.palette.inkMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openExtraPingsSheet(BuildContext context, List<PingPreset> extraPings) {
    final notifier = ref.read(homeControllerProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: sheetCtx.palette.borderStrong,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Kabar Cepat Lainnya',
                  style: Theme.of(sheetCtx).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < extraPings.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  ChunkyPaperButton(
                    tone: extraPings[i].isWarmHighlight
                        ? ChunkyTone.blush
                        : ChunkyTone.paper,
                    onPressed: () {
                      notifier.sendOneTapPing(extraPings[i]);
                      Navigator.of(sheetCtx).pop();
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          KabarIconMapper.iconFor(extraPings[i].emoji),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            KabarIconMapper.cleanUiText(extraPings[i].label),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _enablePushNow() async {
    setState(() => _isEnablingPush = true);
    try {
      final token = await ref
          .read(authRepositoryProvider)
          .registerPushTokenForCurrentUser(requestPermissionIfNeeded: true);
      if (!mounted) return;
      final env = detectBootEnvironment();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            token != null
                ? 'Notifikasi aktif. Kabar dari pasanganmu bakal langsung masuk.'
                : env.isIosBrowser
                ? 'Izin notifikasi belum aktif. Buka brb! dari ikon di layar utama dulu ya.'
                : kIsWeb
                ? 'Izin notifikasi belum aktif. Cek izin situs di browser lalu coba lagi ya.'
                : 'Izin notifikasi belum aktif. Nyalain lewat Pengaturan HP > Aplikasi > brb! ya.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isEnablingPush = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final state = ref.watch(homeControllerProvider);
    final notifier = ref.read(homeControllerProvider.notifier);
    final now = _now;

    ref.listen<String?>(
      homeControllerProvider.select((s) => s.syncErrorMessage),
      (_, errorMessage) {
        if (errorMessage != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(errorMessage)),
          );
          notifier.clearSyncError();
        }
      },
    );

    final partner = state.partnerStatus;
    final etaBadge = partner.formattedEtaBadge(now);
    final etaSubtext = partner.formattedEtaSubtext(now);
    final etaOverdue = partner.isEtaOverdue(now);
    final updatedStamp = partner.formattedUpdatedStamp(now);
    final latestPhoto = state.latestPhoto;
    final showRecentPolaroid =
        latestPhoto != null && latestPhoto.isRecentWithin24h(now);

    final primaryPings = state.pingPresets.take(4).toList();
    final extraPings = state.pingPresets.length > 4
        ? state.pingPresets.skip(4).toList()
        : const <PingPreset>[];

    final content = SafeArea(
      bottom: !widget.embeddedInShell,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pinned top header: transparent adaptive BRB! logo + BeRightBeside! + Settings
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 10, 6),
                child: Row(
                  children: [
                    const BrbBrandMark(logoHeight: 24, showSubtitle: true),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Pengaturan',
                      onPressed: () => _openSettings(context),
                      icon: Icon(
                        Icons.settings_outlined,
                        color: palette.inkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [

                if (widget.isLiveSession && widget.needsPushActivation) ...[
                  const SizedBox(height: 8),
                  ChunkyPaperButton(
                    tone: ChunkyTone.honey,
                    minHeight: 46,
                    enabled: !_isEnablingPush,
                    onPressed: _enablePushNow,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.notifications_active_outlined, size: 18),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _isEnablingPush
                                ? 'Mengaktifkan notifikasi...'
                                : 'Aktifkan Notifikasi di HP Ini',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (widget.nudgePrefs.isPausedNow) ...[
                  const SizedBox(height: 8),
                  Material(
                    color: palette.bgPaper,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _openSettings(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: palette.borderInk,
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.pause_circle_outline_rounded,
                              size: 16,
                              color: palette.inkMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Pengingat sedang istirahat sebentar',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            Text(
                              'Atur',
                              style: KabarTheme.monoStamp(
                                context,
                                fontSize: 11,
                                color: palette.accentTerracotta,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // BLOCK 1: PARTNER STATUS CARD (Pure status + smart ETA + 2 clear actions)
                PaperCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${partner.partnerName.toUpperCase()} · $updatedStamp',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KabarTheme.monoStamp(
                                context,
                                fontSize: 12,
                                color: palette.inkMuted,
                              ),
                            ),
                          ),
                          if (etaBadge != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (etaOverdue
                                        ? palette.accentHoney
                                        : palette.accentSage)
                                    .withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: etaOverdue
                                      ? palette.accentHoneyLip
                                      : palette.accentSage,
                                  width: 1.2,
                                ),
                              ),
                              child: Text(
                                etaBadge,
                                style: KabarTheme.monoStamp(
                                  context,
                                  fontSize: 12,
                                  color: palette.inkPrimary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (partner.partnerCalmBadge != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: palette.bgPaper,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: palette.borderInk,
                              width: 1.1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                partner.partnerCalmBadge == 'Sedang jam tidur'
                                    ? Icons.bedtime_outlined
                                    : Icons.pause_circle_outline_rounded,
                                size: 14,
                                color: palette.inkMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                partner.partnerCalmBadge!,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Icon(
                            KabarIconMapper.iconFor(partner.emoji),
                            size: 24,
                            color: palette.accentTerracotta,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  KabarIconMapper.cleanUiText(
                                    partner.statusLabel,
                                  ),
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                if (etaSubtext != null)
                                  Text(
                                    etaSubtext,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (partner.note != null && partner.note!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          '"${partner.note!}"',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: palette.inkPrimary,
                                fontStyle: FontStyle.italic,
                              ),
                        ),
                      ],
                      if (partner.lastReplySent != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Balasan terakhirmu: ${partner.lastReplySent}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (showRecentPolaroid) ...[
                        const SizedBox(height: 12),
                        _LatestPolaroidStrip(
                          photo: latestPhoto,
                          myUid: widget.uid ?? '',
                          now: now,
                          onTap: () => _openPolaroidViewer(context, latestPhoto),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _PartnerActionButton(
                              icon: Icons.reply_rounded,
                              label: 'Balas cepat',
                              onTap: () => _openQuickReplySheet(
                                context,
                                partner.partnerName,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _PartnerActionButton(
                              icon: Icons.waving_hand_rounded,
                              label: 'Sapa dia',
                              isAccent: true,
                              onTap: () => _openGentleNudgeSheet(
                                context,
                                partner.partnerName,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (state.myHeadsUp != null) ...[
                  const SizedBox(height: 12),
                  Material(
                    color: palette.accentHoney.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _openExtendSheet(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: palette.accentHoneyLip,
                            width: 1.4,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              KabarIconMapper.iconFor(state.myHeadsUp!.emoji),
                              size: 18,
                              color: palette.inkPrimary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                state.myHeadsUp!.isOverdue(now)
                                    ? '${KabarIconMapper.cleanUiText(state.myHeadsUp!.label)} (udah lewat ${CoupleSyncRepository.formatClock(state.myHeadsUp!.eta)})'
                                    : '${KabarIconMapper.cleanUiText(state.myHeadsUp!.label)} s/d ${CoupleSyncRepository.formatClock(state.myHeadsUp!.eta)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Ubah →',
                              style: KabarTheme.monoStamp(
                                context,
                                fontSize: 12,
                                color: palette.inkPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 22),

                // BLOCK 2: YOUR ACTIONS (THUMB ZONE — 4 Primary Pings + Lagi Sibuk Dulu)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'KABAR CEPAT',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _openEditPresetsSheet(context),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.inkMuted,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: const Size(48, 36),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('Atur'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Lightweight 2-column rows (no nested shrinkWrap GridView)
                for (var i = 0; i < primaryPings.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _PingButtonTile(
                          preset: primaryPings[i],
                          isSent: state.justSentPingId == primaryPings[i].id,
                          onTap: () => notifier.sendOneTapPing(primaryPings[i]),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (i + 1 < primaryPings.length)
                        Expanded(
                          child: _PingButtonTile(
                            preset: primaryPings[i + 1],
                            isSent:
                                state.justSentPingId == primaryPings[i + 1].id,
                            onTap: () =>
                                notifier.sendOneTapPing(primaryPings[i + 1]),
                          ),
                        )
                      else
                        const Expanded(child: SizedBox.shrink()),
                    ],
                  ),
                ],

                if (extraPings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  if (extraPings.length == 1)
                    _PingButtonTile(
                      preset: extraPings.first,
                      isSent: state.justSentPingId == extraPings.first.id,
                      onTap: () => notifier.sendOneTapPing(extraPings.first),
                    )
                  else
                    ChunkyPaperButton(
                      tone: ChunkyTone.paper,
                      minHeight: 50,
                      semanticsLabel: 'Lihat kabar cepat lainnya',
                      onPressed: () => _openExtraPingsSheet(context, extraPings),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.more_horiz_rounded, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Lainnya (+${extraPings.length})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],

                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: ChunkyPaperButton(
                        tone: ChunkyTone.terracotta,
                        minHeight: 64,
                        isMediumHaptic: true,
                        semanticsLabel:
                            'Lagi sibuk dulu, beri tahu sampai jam berapa',
                        onPressed: () => _openBusySheet(context),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.schedule_rounded, size: 20),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Lagi sibuk dulu',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    'Atur sampai jam berapa',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: palette.onAccent,
                                          fontSize: 11,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ChunkyPaperButton(
                        tone: ChunkyTone.paper,
                        minHeight: 64,
                        isMediumHaptic: true,
                        semanticsLabel: 'Kirim foto langsung dari kamera',
                        onPressed: _openPolaroidCamera,
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.photo_camera_rounded, size: 20),
                            SizedBox(height: 2),
                            Text(
                              'Kirim Foto',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.hasExtraMenus) ...[
                  const SizedBox(height: 10),
                  ChunkyPaperButton(
                    tone: ChunkyTone.blush,
                    minHeight: 52,
                    isMediumHaptic: true,
                    semanticsLabel: 'Kirim kabar kalau lagi sedih atau butuh ditemani',
                    onPressed: () =>
                        _openMoodSheet(context, partner.partnerName),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.favorite_border_rounded, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Lagi sedih / butuh ditemenin',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.embeddedInShell) {
      return content;
    }

    return Scaffold(
      body: StationeryBackdrop(child: content),
    );
  }
}

class _PingButtonTile extends StatelessWidget {
  const _PingButtonTile({
    required this.preset,
    required this.isSent,
    required this.onTap,
  });

  final PingPreset preset;
  final bool isSent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cleanLabel = KabarIconMapper.cleanUiText(preset.label);
    return ChunkyPaperButton(
      key: ValueKey(preset.id),
      tone: isSent
          ? ChunkyTone.sage
          : preset.isWarmHighlight
          ? ChunkyTone.blush
          : ChunkyTone.paper,
      minHeight: 60,
      semanticsLabel: 'Kirim kabar $cleanLabel',
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSent ? Icons.check_rounded : KabarIconMapper.iconFor(preset.emoji),
            size: 18,
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              isSent ? 'Terkirim' : cleanLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _LatestPolaroidStrip extends StatelessWidget {
  const _LatestPolaroidStrip({
    required this.photo,
    required this.myUid,
    required this.now,
    required this.onTap,
  });

  final PolaroidPhoto photo;
  final String myUid;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fromLabel = photo.senderUid == myUid ? 'Kamu' : photo.senderName;

    return Material(
      color: palette.bgPaper,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.borderInk, width: 1.2),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: PolaroidImageBox(
                  coupleId: photo.coupleId,
                  photoId: photo.id,
                  borderRadius: 10,
                  cacheWidth: 168,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'POLAROID · $fromLabel · ${photo.formattedStamp(now)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KabarTheme.monoStamp(
                        context,
                        fontSize: 10,
                        color: palette.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      photo.caption.isNotEmpty
                          ? photo.caption
                          : 'Ketuk untuk lihat Polaroid penuh',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: palette.inkPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: palette.inkMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PartnerActionButton extends StatelessWidget {
  const _PartnerActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isAccent = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isAccent;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: isAccent
          ? palette.accentBlush.withValues(alpha: 0.28)
          : palette.bgPaper,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isAccent ? palette.accentBlushLip : palette.borderInk,
              width: 1.3,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 17,
                color: isAccent ? palette.accentTerracotta : palette.inkPrimary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: palette.inkPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
