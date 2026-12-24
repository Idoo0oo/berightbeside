import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:material_ui/material_ui.dart';

/// Adaptive transparent BRB! logo mark (Light & Dark variants) with optional
/// compact stacked `BeRightBeside!` subtitle.
class BrbBrandMark extends StatelessWidget {
  const BrbBrandMark({
    super.key,
    this.logoHeight = 24,
    this.showSubtitle = true,
    this.alignment = CrossAxisAlignment.start,
  });

  final double logoHeight;
  final bool showSubtitle;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final assetPath = isDark
        ? 'assets/images/brb_logo_dark.png'
        : 'assets/images/brb_logo_light.png';

    return Semantics(
      label: 'brb! BeRightBeside',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: alignment,
        children: [
          Image.asset(
            assetPath,
            height: logoHeight,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => Text(
              'brb!',
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontSize: logoHeight,
                  ),
            ),
          ),
          if (showSubtitle) ...[
            const SizedBox(height: 2),
            Text(
              'BeRightBeside!',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: logoHeight >= 36 ? 13 : 10.5,
                    letterSpacing: 0.4,
                    fontWeight: FontWeight.w700,
                    color: palette.inkMuted,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
