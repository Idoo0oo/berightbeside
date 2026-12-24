import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:material_ui/material_ui.dart';

class StepProgressPill extends StatelessWidget {
  const StepProgressPill({
    super.key,
    required this.currentStep,
    required this.totalSteps,
  });

  final int currentStep;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: palette.bgPaper,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.borderInk, width: 1.2),
      ),
      child: Text(
        'LANGKAH $currentStep DARI $totalSteps',
        style: KabarTheme.monoStamp(
          context,
          fontSize: 11,
          color: palette.inkMuted,
        ),
      ),
    );
  }
}
