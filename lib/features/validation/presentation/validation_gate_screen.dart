import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/config/app_release_info.dart';
import '../../../core/theme/kabar_palette.dart';
import '../../../core/theme/kabar_theme.dart';
import '../../../core/utils/app_diagnostic_log.dart';
import '../../../core/utils/boot_metrics.dart';
import '../../../shared/providers/theme_mode_provider.dart';
import '../../../shared/widgets/chunky_paper_button.dart';
import '../../../shared/widgets/dashed_divider.dart';
import '../../../shared/widgets/mochi_cat_widget.dart';
import '../../../shared/widgets/paper_card.dart';
import '../data/push_validation_service.dart';

class ValidationGateScreen extends ConsumerStatefulWidget {
  const ValidationGateScreen({
    super.key,
    required this.onOpenHome,
    this.service = const PushValidationService(),
  });

  final VoidCallback onOpenHome;
  final PushValidationService service;

  @override
  ConsumerState<ValidationGateScreen> createState() =>
      _ValidationGateScreenState();
}

class _ValidationGateScreenState extends ConsumerState<ValidationGateScreen> {
  late final BootEnvironmentInfo _envInfo;
  int? _coldStartMs;
  bool _isRequestingPermission = false;
  bool _isSendingPush = false;
  String? _fcmToken;
  String _statusMessage =
      'Tap tombol di bawah untuk menguji izin notifikasi di perangkat ini.';
  bool _isSuccessStatus = false;
  StreamSubscription<RemoteMessage>? _foregroundSub;

  @override
  void initState() {
    super.initState();
    _envInfo = detectBootEnvironment();
    if (widget.service.isFirebaseReady) {
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        if (!mounted) return;
        final title =
            message.notification?.title ?? message.data['title'] ?? 'brb!';
        final body =
            message.notification?.body ?? message.data['body'] ?? 'Push masuk!';
        setState(() {
          _statusMessage = 'Push diterima di foreground: $title — $body';
          _isSuccessStatus = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$title: $body')),
        );
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _coldStartMs = measureColdStartMs();
      });
    });
  }

  @override
  void dispose() {
    _foregroundSub?.cancel();
    super.dispose();
  }

  Future<void> _handleRequestPermission() async {
    setState(() => _isRequestingPermission = true);
    final result = await widget.service.requestPermissionAndToken();
    AppDiagnosticLog.instance.record(
      'PUSH',
      'Izin notif: granted=${result.isGranted}, hasToken=${result.fcmToken != null}',
    );
    if (!mounted) return;
    setState(() {
      _isRequestingPermission = false;
      _fcmToken = result.fcmToken ?? _fcmToken;
      _statusMessage = result.statusMessage;
      _isSuccessStatus = result.isGranted && result.fcmToken != null;
    });
  }

  Future<void> _handleSendTestPush() async {
    final token = _fcmToken;
    if (token == null || token.isEmpty) return;
    setState(() => _isSendingPush = true);
    final result = await widget.service.sendSelfTestPush(fcmToken: token);
    AppDiagnosticLog.instance.record(
      'PUSH',
      'Tes push: success=${result.success}',
    );
    if (!mounted) return;
    setState(() {
      _isSendingPush = false;
      _statusMessage = result.message;
      _isSuccessStatus = result.success;
    });
  }

  Future<void> _copyDiagnosticLog() async {
    final text = AppDiagnosticLog.instance.exportText(
      appVersion: AppReleaseInfo.displayVersion,
      platformLabel: _envInfo.platformLabel,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Log sesi disalin.')),
    );
  }

  Future<void> _copyToken() async {
    final token = _fcmToken;
    if (token == null) return;
    await Clipboard.setData(ClipboardData(text: token));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Token disalin ke clipboard ✓')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final themeMode = ref.watch(themeModeProvider);
    final coldMs = _coldStartMs;
    final isColdStartPass = coldMs != null && coldMs <= 3000;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const MochiCatWidget(mood: PetMood.happy, size: 46),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PHASE 1 · VALIDATION GATE',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            Text(
                              'Uji Push & Cold-Start',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Ganti tema (Siang/Malam)',
                        onPressed: () =>
                            ref.read(themeModeProvider.notifier).cycleTheme(),
                        icon: Icon(
                          switch (themeMode) {
                            ThemeMode.dark => Icons.dark_mode_rounded,
                            ThemeMode.light => Icons.light_mode_rounded,
                            ThemeMode.system => Icons.brightness_auto_rounded,
                          },
                          color: palette.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  PaperCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'PERANGKAT & KECEPATAN',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isColdStartPass
                                    ? palette.accentSage.withValues(alpha: 0.18)
                                    : palette.accentHoney.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isColdStartPass
                                      ? palette.accentSage
                                      : palette.accentHoneyLip,
                                ),
                              ),
                              child: Text(
                                coldMs == null
                                    ? 'MENGUKUR...'
                                    : isColdStartPass
                                    ? 'GO ≤ 3.0s'
                                    : 'CEK ULANG',
                                style: KabarTheme.monoStamp(
                                  context,
                                  fontSize: 11,
                                  color: palette.inkPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              coldMs == null ? '--' : '$coldMs',
                              style: KabarTheme.monoStamp(
                                context,
                                fontSize: 32,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'ms sampai siap tap',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const DashedDivider(),
                        const SizedBox(height: 12),
                        _StatusLine(
                          label: 'Target',
                          value: _envInfo.platformLabel,
                        ),
                        const SizedBox(height: 6),
                        _StatusLine(
                          label: 'Firebase SDK',
                          value: widget.service.isFirebaseReady
                              ? 'Terhubung ✓'
                              : 'Belum konfigurasi',
                        ),
                        const SizedBox(height: 6),
                        _StatusLine(
                          label: 'Worker API',
                          value: AppConfig.hasWorkerUrl
                              ? 'Terpasang ✓'
                              : 'Belum diisi',
                        ),
                      ],
                    ),
                  ),
                  if (_envInfo.isIosBrowser && !_envInfo.isStandalonePwa) ...[
                    const SizedBox(height: 14),
                    PaperCard(
                      isSecondary: true,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.phone_iphone_rounded,
                            size: 20,
                            color: palette.accentTerracotta,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Khusus iPhone: tap Share di Safari → "Add to Home Screen", lalu buka brb! dari ikon Home Screen supaya izin notifikasi muncul.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  PaperCard(
                    isSecondary: true,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'STATUS PUSH NOTIFICATION',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _statusMessage,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: _isSuccessStatus
                                ? palette.accentSage
                                : palette.inkPrimary,
                          ),
                        ),
                        if (_fcmToken != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: palette.bgElevated,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: palette.borderInk),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Token: ${PushValidationService.maskToken(_fcmToken!)}',
                                    style: KabarTheme.monoStamp(
                                      context,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _copyToken,
                                  child: const Text('Salin'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  ChunkyPaperButton(
                    tone: ChunkyTone.terracotta,
                    isMediumHaptic: true,
                    enabled: !_isRequestingPermission,
                    semanticsLabel: 'Aktifkan Notifikasi',
                    onPressed: _handleRequestPermission,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.notifications_active_outlined, size: 18),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _isRequestingPermission
                                ? 'Meminta izin...'
                                : 'Aktifkan Notifikasi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  ChunkyPaperButton(
                    tone: ChunkyTone.sage,
                    enabled: _fcmToken != null && !_isSendingPush,
                    semanticsLabel: 'Kirim Tes Push',
                    onPressed: _fcmToken != null ? _handleSendTestPush : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.send_rounded, size: 17),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _isSendingPush
                                ? 'Menjadwalkan push...'
                                : 'Tes Push Lock Screen (Delay 6 dtk)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const DashedDivider(),
                  const SizedBox(height: 14),
                  PaperCard(
                    padding: const EdgeInsets.all(14),
                    child: ValueListenableBuilder<int>(
                      valueListenable: AppDiagnosticLog.instance.revision,
                      builder: (ctx, _, _) {
                        final logs = AppDiagnosticLog.instance.entries;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'LOG SESI (${logs.length}/${AppDiagnosticLog.maxEntries})',
                                    style:
                                        Theme.of(ctx).textTheme.labelSmall,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _copyDiagnosticLog,
                                  child: const Text('Salin'),
                                ),
                                if (logs.isNotEmpty)
                                  TextButton(
                                    onPressed: AppDiagnosticLog.instance.clear,
                                    child: const Text('Bersihkan'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Container(
                              constraints: const BoxConstraints(maxHeight: 160),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: palette.bgPaper,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: palette.borderInk,
                                  width: 1.2,
                                ),
                              ),
                              child: logs.isEmpty
                                  ? Text(
                                      'Belum ada catatan di sesi ini. Tanpa token penuh, email, atau isi pesan.',
                                      style: Theme.of(ctx).textTheme.bodySmall,
                                    )
                                  : SingleChildScrollView(
                                      child: SelectableText(
                                        logs
                                            .reversed
                                            .map((e) => e.formatLine())
                                            .join('\n'),
                                        style: KabarTheme.monoStamp(
                                          ctx,
                                          fontSize: 11,
                                          color: palette.inkMuted,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  ChunkyPaperButton(
                    tone: ChunkyTone.paper,
                    semanticsLabel: 'Buka Preview Ruang brb!',
                    onPressed: widget.onOpenHome,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.mail_outline_rounded, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Buka Ruang brb! (Preview UI) →',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            style: KabarTheme.monoStamp(context, fontSize: 12),
          ),
        ),
      ],
    );
  }
}
