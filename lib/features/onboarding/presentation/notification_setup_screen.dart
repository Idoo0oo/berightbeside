import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/utils/boot_metrics.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/shared/widgets/brb_brand_mark.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/dashed_divider.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:kabar/shared/widgets/step_progress_pill.dart';
import 'package:material_ui/material_ui.dart';

class NotificationSetupScreen extends ConsumerStatefulWidget {
  const NotificationSetupScreen({
    super.key,
    required this.onCompleted,
    required this.onSkip,
    this.onRequestPermission,
  });

  final VoidCallback onCompleted;
  final VoidCallback onSkip;
  final Future<bool> Function()? onRequestPermission;

  @override
  ConsumerState<NotificationSetupScreen> createState() =>
      _NotificationSetupScreenState();
}

class _NotificationSetupScreenState
    extends ConsumerState<NotificationSetupScreen> {
  late final BootEnvironmentInfo _env;
  bool _isBusy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _env = detectBootEnvironment();
  }

  Future<void> _activateNotifications() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      final granted = widget.onRequestPermission != null
          ? await widget.onRequestPermission!()
          : (await ref
                    .read(authRepositoryProvider)
                    .registerPushTokenForCurrentUser(
                      requestPermissionIfNeeded: true,
                    )) !=
                null;

      if (!mounted) return;
      if (granted) {
        widget.onCompleted();
      } else {
        setState(() {
          if (_env.isIosBrowser) {
            _statusMessage =
                'Notifikasi belum aktif. Pastikan kamu buka brb! dari ikon di layar utama, lalu izinkan notifikasi.';
          } else if (kIsWeb) {
            _statusMessage =
                'Izin notifikasi belum aktif. Cek pengaturan izin situs di browser lalu coba lagi.';
          } else {
            _statusMessage =
                'Izin notifikasi belum aktif. Nanti bisa kamu nyalain lagi lewat Pengaturan HP.';
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Belum berhasil mengaktifkan notifikasi. Coba lagi sebentar ya.';
      });
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isIosWeb = kIsWeb && _env.isIosBrowser;
    final isAndroidWeb = kIsWeb && _env.isAndroidBrowser;

    final tipsTitle = isIosWeb
        ? 'TIPS SINGKAT IOS'
        : isAndroidWeb
        ? 'TIPS SINGKAT ANDROID WEB'
        : kIsWeb
        ? 'TIPS SINGKAT BROWSER'
        : 'TIPS SINGKAT ANDROID';

    return Scaffold(
      body: StationeryBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Pinned top header (consistent with Auth & Pairing screens)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
                    child: Row(
                      children: [
                        Flexible(
                          child: BrbBrandMark(logoHeight: 24, showSubtitle: true),
                        ),
                      ],
                    ),
                  ),

                  // Scrollable body
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(
                            child: StepProgressPill(currentStep: 3, totalSteps: 3),
                          ),
                          const SizedBox(height: 20),
                          Center(
                            child: Container(
                              width: 78,
                              height: 78,
                              decoration: BoxDecoration(
                                color: palette.accentTerracotta
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: palette.accentTerracotta,
                                  width: 1.6,
                                ),
                              ),
                              child: Icon(
                                Icons.notifications_active_rounded,
                                size: 38,
                                color: palette.accentTerracotta,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Aktifkan Notifikasi',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Biar kabar dari pasanganmu langsung muncul di layar HP.',
                            textAlign: TextAlign.center,
                            style:
                                Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: palette.inkMuted,
                                    ),
                          ),
                          const SizedBox(height: 20),
                          PaperCard(
                            isSecondary: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  tipsTitle,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                const SizedBox(height: 12),
                                if (isIosWeb) ...[
                                  const _TipRow(
                                    icon: Icons.ios_share_rounded,
                                    text:
                                        'Pasang dulu ke layar utama lewat tombol Share di Safari, lalu pilih "Add to Home Screen".',
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 10),
                                    child: DashedDivider(),
                                  ),
                                  const _TipRow(
                                    icon: Icons.touch_app_rounded,
                                    text:
                                        'Buka dari ikon brb! di layar utama, lalu ketuk tombol aktifkan di bawah.',
                                  ),
                                ] else if (isAndroidWeb) ...[
                                  const _TipRow(
                                    icon: Icons.add_to_home_screen_rounded,
                                    text:
                                        'Ketuk titik tiga di pojok kanan Chrome, lalu pilih "Tambahkan ke layar utama".',
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 10),
                                    child: DashedDivider(),
                                  ),
                                  const _TipRow(
                                    icon: Icons.notifications_none_rounded,
                                    text:
                                        'Ketuk tombol di bawah lalu pilih Izinkan agar kabar langsung muncul.',
                                  ),
                                ] else if (kIsWeb) ...[
                                  const _TipRow(
                                    icon: Icons.notifications_none_rounded,
                                    text:
                                        'Ketuk tombol di bawah lalu pilih Izinkan pada jendela izin notifikasi browser.',
                                  ),
                                ] else ...[
                                  const _TipRow(
                                    icon: Icons.notifications_none_rounded,
                                    text:
                                        'Ketuk tombol di bawah lalu pilih Izinkan saat muncul permintaan.',
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 10),
                                    child: DashedDivider(),
                                  ),
                                  const _TipRow(
                                    icon: Icons.battery_charging_full_rounded,
                                    text:
                                        'Di Pengaturan HP, atur baterai brb! ke "Tidak dibatasi" biar notifikasi nggak ketahan.',
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (_statusMessage != null) ...[
                            const SizedBox(height: 14),
                            PaperCard(
                              padding: const EdgeInsets.all(14),
                              child: Text(
                                _statusMessage!,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: palette.accentTerracotta,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 22),
                          ChunkyPaperButton(
                            tone: ChunkyTone.terracotta,
                            isMediumHaptic: true,
                            enabled: !_isBusy,
                            semanticsLabel: 'Aktifkan notifikasi brb!',
                            onPressed: _activateNotifications,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.notifications_active_rounded,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _isBusy
                                        ? 'Menyiapkan notifikasi...'
                                        : 'Aktifkan Notifikasi',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: _isBusy ? null : widget.onSkip,
                            child: Text(
                              'Nanti saja',
                              style: TextStyle(
                                color: palette.inkMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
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

class _TipRow extends StatelessWidget {
  const _TipRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: palette.accentTerracotta),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}
