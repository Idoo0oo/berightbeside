import 'package:flutter/services.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:material_ui/material_ui.dart';

enum ChunkyTone { paper, terracotta, sage, honey, blush }

class ChunkyPaperButton extends StatefulWidget {
  const ChunkyPaperButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.tone = ChunkyTone.paper,
    this.borderRadius = 18,
    this.minHeight = 56,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    this.isMediumHaptic = false,
    this.semanticsLabel,
    this.enabled = true,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final ChunkyTone tone;
  final double borderRadius;
  final double minHeight;
  final EdgeInsetsGeometry padding;
  final bool isMediumHaptic;
  final String? semanticsLabel;
  final bool enabled;

  @override
  State<ChunkyPaperButton> createState() => _ChunkyPaperButtonState();
}

class _ChunkyPaperButtonState extends State<ChunkyPaperButton> {
  bool _isPressed = false;

  bool get _isInteractive => widget.enabled && widget.onPressed != null;

  @override
  void didUpdateWidget(covariant ChunkyPaperButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isInteractive && _isPressed) {
      _isPressed = false;
    }
  }

  void _setPressed(bool value) {
    if (value && !_isInteractive) return;
    if (_isPressed == value) return;
    setState(() => _isPressed = value);
  }

  void _handleTap() {
    if (!_isInteractive) return;
    if (widget.isMediumHaptic) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = _resolveColors(palette);
    final lipOffset = _isPressed ? 1.0 : 4.0;
    final pressShift = _isPressed ? 3.0 : 0.0;

    return Semantics(
      button: true,
      enabled: _isInteractive,
      label: widget.semanticsLabel,
      excludeSemantics: widget.semanticsLabel != null,
      child: FocusableActionDetector(
        enabled: _isInteractive,
        mouseCursor: _isInteractive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _handleTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: _handleTap,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 70),
              curve: Curves.easeOut,
              constraints: BoxConstraints(minHeight: widget.minHeight),
              transform: Matrix4.translationValues(0, pressShift, 0),
              padding: widget.padding,
              decoration: BoxDecoration(
                color: _isInteractive
                    ? colors.background
                    : colors.background.withValues(alpha: 0.58),
                borderRadius: BorderRadius.circular(widget.borderRadius),
                border: Border.all(
                  color: colors.border,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.lip,
                    offset: Offset(0, lipOffset),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: DefaultTextStyle.merge(
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colors.foreground,
                    ),
                child: IconTheme.merge(
                  data: IconThemeData(color: colors.foreground, size: 18),
                  child: Center(child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  _ChunkyColors _resolveColors(KabarPalette palette) {
    return switch (widget.tone) {
      ChunkyTone.paper => _ChunkyColors(
          background: palette.bgElevated,
          border: palette.borderInk,
          lip: palette.borderStrong,
          foreground: palette.inkPrimary,
        ),
      ChunkyTone.terracotta => _ChunkyColors(
          background: palette.accentTerracotta,
          border: palette.accentTerracottaLip,
          lip: palette.accentTerracottaLip,
          foreground: palette.onAccent,
        ),
      ChunkyTone.sage => _ChunkyColors(
          background: palette.accentSage,
          border: palette.accentSageLip,
          lip: palette.accentSageLip,
          foreground: palette.onAccent,
        ),
      ChunkyTone.honey => _ChunkyColors(
          background: palette.accentHoney,
          border: palette.accentHoneyLip,
          lip: palette.accentHoneyLip,
          foreground: const Color(0xFF2C221E),
        ),
      ChunkyTone.blush => _ChunkyColors(
          background: palette.accentBlush,
          border: palette.accentBlushLip,
          lip: palette.accentBlushLip,
          foreground: const Color(0xFF2C221E),
        ),
    };
  }
}

class _ChunkyColors {
  const _ChunkyColors({
    required this.background,
    required this.border,
    required this.lip,
    required this.foreground,
  });

  final Color background;
  final Color border;
  final Color lip;
  final Color foreground;
}
