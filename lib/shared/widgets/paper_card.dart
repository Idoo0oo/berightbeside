import 'package:material_ui/material_ui.dart';
import '../../core/theme/kabar_palette.dart';

class PaperCard extends StatelessWidget {
  const PaperCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.isSecondary = false,
    this.borderRadius = 22,
    this.showSubtleLip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool isSecondary;
  final double borderRadius;
  final bool showSubtleLip;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: isSecondary ? palette.bgPaper : palette.bgElevated,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: palette.borderInk, width: 1.2),
        boxShadow: showSubtleLip && !isSecondary
            ? [
                BoxShadow(
                  color: palette.borderInk.withValues(alpha: 0.7),
                  offset: const Offset(0, 3),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}
