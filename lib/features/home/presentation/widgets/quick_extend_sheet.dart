import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';
import 'package:material_ui/material_ui.dart';

class QuickExtendSheet extends ConsumerWidget {
  const QuickExtendSheet({super.key});

  void _extend(
    BuildContext context,
    WidgetRef ref,
    Duration extra,
    String label,
  ) {
    ref.read(homeControllerProvider.notifier).extendHeadsUp(extra);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Oke, diperpanjang $label ya.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final state = ref.watch(homeControllerProvider);
    final active = state.myHeadsUp;
    final title = active == null
        ? 'Udah lewat jamnya nih.'
        : 'Masih ${KabarIconMapper.cleanUiText(active.label).toLowerCase()}?';

    return SafeArea(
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
                  color: palette.borderStrong,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                MochiCatWidget(
                  mood: PetMood.lonely,
                  stage: state.petStage,
                  size: 56,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        'Masih nanggung? Perpanjang aja bentar.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: ChunkyPaperButton(
                    tone: ChunkyTone.honey,
                    minHeight: 50,
                    semanticsLabel: 'Perpanjang 30 menit',
                    onPressed: () => _extend(
                      context,
                      ref,
                      const Duration(minutes: 30),
                      '30 menit',
                    ),
                    child: const Text('+30 mnt'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChunkyPaperButton(
                    tone: ChunkyTone.honey,
                    minHeight: 50,
                    semanticsLabel: 'Perpanjang 1 jam',
                    onPressed: () => _extend(
                      context,
                      ref,
                      const Duration(hours: 1),
                      '1 jam',
                    ),
                    child: const Text('+1 jam'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ChunkyPaperButton(
                    tone: ChunkyTone.honey,
                    minHeight: 50,
                    semanticsLabel: 'Perpanjang 2 jam',
                    onPressed: () => _extend(
                      context,
                      ref,
                      const Duration(hours: 2),
                      '2 jam',
                    ),
                    child: const Text('+2 jam'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ChunkyPaperButton(
              tone: ChunkyTone.sage,
              isMediumHaptic: true,
              semanticsLabel: 'Sudah selesai, aku aman',
              onPressed: () {
                ref.read(homeControllerProvider.notifier).finishHeadsUpSafe();
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Udah dikabarin kamu aman.'),
                  ),
                );
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.waving_hand_rounded, size: 18),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Udah kelar, aku aman!',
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
    );
  }
}
