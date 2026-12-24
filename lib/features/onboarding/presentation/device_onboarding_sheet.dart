import 'package:flutter/foundation.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/utils/boot_metrics.dart';
import 'package:kabar/shared/widgets/brb_brand_mark.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/dashed_divider.dart';
import 'package:material_ui/material_ui.dart';

class DeviceOnboardingSheet extends StatelessWidget {
  const DeviceOnboardingSheet({super.key, this.onDone});

  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final env = detectBootEnvironment();
    final isIosWeb = kIsWeb && env.isIosBrowser;
    final isAndroidWeb = kIsWeb && env.isAndroidBrowser;

    return SafeArea(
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
                    color: palette.borderStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Center(
                child: BrbBrandMark(
                  logoHeight: 40,
                  showSubtitle: true,
                  alignment: CrossAxisAlignment.center,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Biar Notifikasi Langsung Masuk',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Cukup atur sekali biar kabar dari pasanganmu nggak kelewat.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              if (isIosWeb) ...[
                const _GuideStep(
                  icon: Icons.ios_share_rounded,
                  title: '1. Pasang ke Layar Utama lewat Safari',
                  subtitle:
                      'Buka berightbeside.web.app di Safari, ketuk Share, lalu pilih "Add to Home Screen".',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: DashedDivider(),
                ),
                const _GuideStep(
                  icon: Icons.notifications_active_outlined,
                  title: '2. Buka dari ikon brb! & izinkan notifikasi',
                  subtitle:
                      'Di iOS, notifikasi baru aktif kalau brb! dibuka dari ikon di layar utama.',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: DashedDivider(),
                ),
                const _GuideStep(
                  icon: Icons.do_not_disturb_on_outlined,
                  title: '3. Cek Mode Fokus (Opsional)',
                  subtitle:
                      'Kalau sering pakai Mode Fokus, masukin brb! ke daftar aplikasi yang diizinkan ya.',
                ),
              ] else if (isAndroidWeb) ...[
                const _GuideStep(
                  icon: Icons.add_to_home_screen_rounded,
                  title: '1. Pasang ke Layar Utama (Opsional)',
                  subtitle:
                      'Di Chrome Android, ketuk menu titik tiga lalu pilih "Install app" atau "Tambahkan ke layar utama".',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: DashedDivider(),
                ),
                const _GuideStep(
                  icon: Icons.notifications_active_outlined,
                  title: '2. Izinkan Notifikasi Browser',
                  subtitle:
                      'Pastikan izin notifikasi situs berightbeside.web.app aktif agar kabar langsung masuk.',
                ),
              ] else if (kIsWeb) ...[
                const _GuideStep(
                  icon: Icons.notifications_active_outlined,
                  title: 'Izinkan Notifikasi Browser',
                  subtitle:
                      'Pastikan izin notifikasi situs berightbeside.web.app aktif di pengaturan browser.',
                ),
              ] else ...[
                const _GuideStep(
                  icon: Icons.battery_charging_full_rounded,
                  title: '1. Atur Baterai ke "Tidak dibatasi"',
                  subtitle:
                      'Buka Pengaturan HP > Aplikasi > brb! > Baterai, lalu pilih "Tidak dibatasi" biar notifikasi nggak telat masuk.',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: DashedDivider(),
                ),
                const _GuideStep(
                  icon: Icons.notifications_active_outlined,
                  title: '2. Izinkan Notifikasi',
                  subtitle:
                      'Pastikan izin notifikasi brb! aktif supaya kabar cepat dan pengingat lembut langsung muncul.',
                ),
              ],
              const SizedBox(height: 20),
              ChunkyPaperButton(
                tone: ChunkyTone.terracotta,
                isMediumHaptic: true,
                onPressed: () {
                  Navigator.of(context).pop();
                  onDone?.call();
                },
                child: const Text('Oke, Paham'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuideStep extends StatelessWidget {
  const _GuideStep({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: palette.bgPaper,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.borderInk, width: 1.2),
          ),
          child: Icon(icon, size: 20, color: palette.accentTerracotta),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 2),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
