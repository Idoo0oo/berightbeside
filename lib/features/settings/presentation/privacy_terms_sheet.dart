import 'package:kabar/core/config/app_config.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/dashed_divider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class PrivacyTermsSheet extends StatelessWidget {
  const PrivacyTermsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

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
              Text(
                'Privasi & Ketentuan',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Ringkas dan jelas, apa adanya.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              const _PrivacyPoint(
                title: 'Data apa yang disimpan',
                body:
                    'Email untuk masuk, nama panggilan, status kabar terakhir, catatan harian (disimpan maksimal 7 hari), foto dan caption dari kamera (disimpan privat sampai dihapus atau lepas koneksi), pengaturan jam tidur, dan izin notifikasi HP.',
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: DashedDivider(),
              ),
              const _PrivacyPoint(
                title: 'Siapa yang bisa melihat',
                body:
                    'Hanya kamu dan 1 pasangan yang terhubung di ruang berdua. Tidak ada iklan, tidak ada pelacak lokasi GPS, dan data tidak pernah dijual ke pihak mana pun.',
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: DashedDivider(),
              ),
              const _PrivacyPoint(
                title: 'Kendali penuh ada di kamu',
                body:
                    'Kamu bisa menjeda notifikasi, melepas koneksi pasangan, atau menghapus akun secara permanen kapan saja lewat menu Pengaturan.',
              ),
              const SizedBox(height: 18),
              ChunkyPaperButton(
                tone: ChunkyTone.paper,
                minHeight: 46,
                onPressed: () async {
                  final ok = await launchUrl(
                    Uri.parse(AppConfig.privacyPolicyUrl),
                    mode: LaunchMode.externalApplication,
                  );
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Belum bisa membuka halaman privasi.'),
                      ),
                    );
                  }
                },
                child: const Text('Buka Halaman Privasi'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrivacyPoint extends StatelessWidget {
  const _PrivacyPoint({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 3),
        Text(body, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
