import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:material_ui/material_ui.dart';

/// Clean warm paper canvas backdrop without noisy patterns.
class StationeryBackdrop extends StatelessWidget {
  const StationeryBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(color: palette.bgCanvas),
      child: child,
    );
  }
}
