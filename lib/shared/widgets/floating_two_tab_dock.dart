import 'package:flutter/services.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:material_ui/material_ui.dart';

class FloatingTwoTabDock extends StatelessWidget {
  const FloatingTwoTabDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.mochiLabel = 'Mochi',
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final String mochiLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: palette.bgElevated,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: palette.borderInk, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: palette.borderStrong.withValues(alpha: 0.8),
                    offset: const Offset(0, 4),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _DockTabItem(
                      icon: selectedIndex == 0
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      label: 'Utama',
                      isSelected: selectedIndex == 0,
                      onTap: () {
                        if (selectedIndex != 0) {
                          HapticFeedback.selectionClick();
                          onSelected(0);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _DockTabItem(
                      icon: selectedIndex == 1
                          ? Icons.auto_awesome_rounded
                          : Icons.auto_awesome_outlined,
                      label: mochiLabel,
                      isSelected: selectedIndex == 1,
                      onTap: () {
                        if (selectedIndex != 1) {
                          HapticFeedback.selectionClick();
                          onSelected(1);
                        }
                      },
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

class _DockTabItem extends StatelessWidget {
  const _DockTabItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? palette.accentTerracotta : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isSelected ? palette.onAccent : palette.inkMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontSize: 14,
                          color: isSelected ? palette.onAccent : palette.inkMuted,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
