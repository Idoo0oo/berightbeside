import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/config/app_config.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/features/settings/data/feedback_repository.dart';
import 'package:kabar/shared/widgets/brb_brand_mark.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/dashed_divider.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class AboutSupportScreen extends ConsumerWidget {
  const AboutSupportScreen({super.key});

  Future<void> _openExternalUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum bisa buka tautannya sekarang.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final supportersAsync = ref.watch(supportersProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Tentang brb!', style: Theme.of(context).textTheme.titleLarge),
      ),
      body: StationeryBackdrop(
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 0. Brand Header (Logo BRB! + arti BeRightBeside!)
                    const Padding(
                      padding: EdgeInsets.only(top: 4, bottom: 14),
                      child: Center(
                        child: BrbBrandMark(
                          logoHeight: 42,
                          showSubtitle: true,
                          alignment: CrossAxisAlignment.center,
                        ),
                      ),
                    ),

                    // 1. Fun Fact / Cerita Pembuat
                    PaperCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.menu_book_rounded,
                                size: 18,
                                color: palette.accentTerracotta,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'KENAPA brb! DIBUAT',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Awalnya aplikasi ini cuma buat dipakai berdua sama pasangan sendiri.',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Masalahnya simpel: kalau lagi fokus kerja, ngoding, atau sibuk di luar, sering lupa ngabarin. Kadang udah kepikiran, tapi malas buka chat dan ngetik panjang, ujungnya malah kelewat lama.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Jadi kepikiran bikin tombol sekali ketuk biar nggak ribet. Tinggal pilih lagi ngapain atau lagi sibuk sampai jam berapa. Sekarang dibuka buat umum, siapa tahu kepakai juga buat kalian.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // 2. Dukungan / Donasi Halus (BagiBagi.co)
                    PaperCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.local_cafe_outlined,
                                size: 18,
                                color: palette.accentHoneyLip,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'BANTU brb! TETAP JALAN',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'brb! gratis dan nggak ada iklan. Kalau merasa terbantu dan mau ikut bantu biaya server atau pengembangan selanjutnya, bisa lewat link di bawah. Nggak wajib kok, dipakai aja udah cukup.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 14),
                          ChunkyPaperButton(
                            tone: ChunkyTone.terracotta,
                            isMediumHaptic: true,
                            semanticsLabel: 'Dukung pengembangan brb! lewat BagiBagi',
                            onPressed: () => _openExternalUrl(
                              context,
                              AppConfig.donationUrl,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.favorite_outline_rounded, size: 18),
                                SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Dukung lewat BagiBagi',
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

                    const SizedBox(height: 14),

                    // 3. Riwayat Pendukung (Nama + Pesan + Nominal)
                    PaperCard(
                      isSecondary: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.volunteer_activism_outlined,
                                size: 18,
                                color: palette.accentSage,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'PENDUKUNG brb!',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          supportersAsync.when(
                            loading: () => Text(
                              'Memuat riwayat pendukung...',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            error: (_, _) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Belum bisa memuat daftar pendukung sekarang.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 6),
                                TextButton.icon(
                                  onPressed: () =>
                                      ref.invalidate(supportersProvider),
                                  icon: const Icon(Icons.refresh_rounded, size: 17),
                                  label: const Text('Coba lagi'),
                                ),
                              ],
                            ),
                            data: (supporters) {
                              if (supporters.isEmpty) {
                                return Text(
                                  'Belum ada riwayat pendukung. Terima kasih udah ikut pakai brb!',
                                  style: Theme.of(context).textTheme.bodySmall,
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < supporters.length; i++) ...[
                                    if (i > 0)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(vertical: 8),
                                        child: DashedDivider(),
                                      ),
                                    _SupporterRow(item: supporters[i]),
                                  ],
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // 4. Credit + Instagram Ditto & Bella
                    PaperCard(
                      isSecondary: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CREDIT',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Dibuat oleh Ditto. Terima kasih buat Bellskie a.k.a Bella, tester pertama yang paling SABAR.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _SocialChipButton(
                                  handle: '@${AppConfig.creatorInstagramHandle}',
                                  onTap: () => _openExternalUrl(
                                    context,
                                    AppConfig.creatorInstagramUrl,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _SocialChipButton(
                                  handle: '@${AppConfig.partnerInstagramHandle}',
                                  onTap: () => _openExternalUrl(
                                    context,
                                    AppConfig.partnerInstagramUrl,
                                  ),
                                ),
                              ),
                            ],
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
      ),
    );
  }
}

class _SupporterRow extends StatelessWidget {
  const _SupporterRow({required this.item});

  final SupporterDonation item;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            if (item.amount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.accentSage.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: palette.accentSage, width: 1.1),
                ),
                child: Text(
                  item.formattedAmount,
                  style: KabarTheme.monoStamp(
                    context,
                    fontSize: 11,
                    color: palette.inkPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (item.message.isNotEmpty || item.formattedDate.isNotEmpty) ...[
          const SizedBox(height: 3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.message.isNotEmpty)
                Expanded(
                  child: Text(
                    item.message,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                const Spacer(),
              if (item.formattedDate.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  item.formattedDate,
                  style: KabarTheme.monoStamp(
                    context,
                    fontSize: 11,
                    color: palette.inkMuted,
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _SocialChipButton extends StatelessWidget {
  const _SocialChipButton({
    required this.handle,
    required this.onTap,
  });

  final String handle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.bgElevated,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.borderInk, width: 1.3),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.alternate_email_rounded,
                size: 15,
                color: palette.accentTerracotta,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  handle.startsWith('@') ? handle.substring(1) : handle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.inkPrimary,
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
}
