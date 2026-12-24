import 'package:material_ui/material_ui.dart';

@immutable
class KabarPalette extends ThemeExtension<KabarPalette> {
  const KabarPalette({
    required this.bgCanvas,
    required this.bgPaper,
    required this.bgElevated,
    required this.inkPrimary,
    required this.inkMuted,
    required this.borderInk,
    required this.borderStrong,
    required this.accentTerracotta,
    required this.accentTerracottaLip,
    required this.accentSage,
    required this.accentSageLip,
    required this.accentHoney,
    required this.accentHoneyLip,
    required this.accentBlush,
    required this.accentBlushLip,
    required this.onAccent,
  });

  final Color bgCanvas;
  final Color bgPaper;
  final Color bgElevated;
  final Color inkPrimary;
  final Color inkMuted;
  final Color borderInk;
  final Color borderStrong;
  final Color accentTerracotta;
  final Color accentTerracottaLip;
  final Color accentSage;
  final Color accentSageLip;
  final Color accentHoney;
  final Color accentHoneyLip;
  final Color accentBlush;
  final Color accentBlushLip;
  final Color onAccent;

  /// Light Mode — Warm Cream Paper (Siang)
  static const KabarPalette light = KabarPalette(
    bgCanvas: Color(0xFFFAF6EE),
    bgPaper: Color(0xFFF3EBDD),
    bgElevated: Color(0xFFFFFDF9),
    inkPrimary: Color(0xFF2C221E),
    inkMuted: Color(0xFF6E5E55),
    borderInk: Color(0xFFDDD0BE),
    borderStrong: Color(0xFFBFA992),
    accentTerracotta: Color(0xFFBE533B),
    accentTerracottaLip: Color(0xFF963D29),
    accentSage: Color(0xFF4F7053),
    accentSageLip: Color(0xFF3A563E),
    accentHoney: Color(0xFFE6B344),
    accentHoneyLip: Color(0xFFBD8C24),
    accentBlush: Color(0xFFE39C94),
    accentBlushLip: Color(0xFFBE756D),
    onAccent: Color(0xFFFFFDF9),
  );

  /// Dark Mode — Warm Espresso Paper (Malam)
  static const KabarPalette dark = KabarPalette(
    bgCanvas: Color(0xFF1B1614),
    bgPaper: Color(0xFF261F1C),
    bgElevated: Color(0xFF322925),
    inkPrimary: Color(0xFFF5EDE4),
    inkMuted: Color(0xFFB5A69B),
    borderInk: Color(0xFF423630),
    borderStrong: Color(0xFF5C4C44),
    accentTerracotta: Color(0xFFE48068),
    accentTerracottaLip: Color(0xFFA94D38),
    accentSage: Color(0xFF89AB8C),
    accentSageLip: Color(0xFF5B7A5E),
    accentHoney: Color(0xFFEBC060),
    accentHoneyLip: Color(0xFFB3882B),
    accentBlush: Color(0xFFEAA9A2),
    accentBlushLip: Color(0xFFB5726B),
    onAccent: Color(0xFF1B1614),
  );

  @override
  KabarPalette copyWith({
    Color? bgCanvas,
    Color? bgPaper,
    Color? bgElevated,
    Color? inkPrimary,
    Color? inkMuted,
    Color? borderInk,
    Color? borderStrong,
    Color? accentTerracotta,
    Color? accentTerracottaLip,
    Color? accentSage,
    Color? accentSageLip,
    Color? accentHoney,
    Color? accentHoneyLip,
    Color? accentBlush,
    Color? accentBlushLip,
    Color? onAccent,
  }) {
    return KabarPalette(
      bgCanvas: bgCanvas ?? this.bgCanvas,
      bgPaper: bgPaper ?? this.bgPaper,
      bgElevated: bgElevated ?? this.bgElevated,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkMuted: inkMuted ?? this.inkMuted,
      borderInk: borderInk ?? this.borderInk,
      borderStrong: borderStrong ?? this.borderStrong,
      accentTerracotta: accentTerracotta ?? this.accentTerracotta,
      accentTerracottaLip: accentTerracottaLip ?? this.accentTerracottaLip,
      accentSage: accentSage ?? this.accentSage,
      accentSageLip: accentSageLip ?? this.accentSageLip,
      accentHoney: accentHoney ?? this.accentHoney,
      accentHoneyLip: accentHoneyLip ?? this.accentHoneyLip,
      accentBlush: accentBlush ?? this.accentBlush,
      accentBlushLip: accentBlushLip ?? this.accentBlushLip,
      onAccent: onAccent ?? this.onAccent,
    );
  }

  @override
  KabarPalette lerp(ThemeExtension<KabarPalette>? other, double t) {
    if (other is! KabarPalette) return this;
    return KabarPalette(
      bgCanvas: Color.lerp(bgCanvas, other.bgCanvas, t)!,
      bgPaper: Color.lerp(bgPaper, other.bgPaper, t)!,
      bgElevated: Color.lerp(bgElevated, other.bgElevated, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      borderInk: Color.lerp(borderInk, other.borderInk, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      accentTerracotta: Color.lerp(accentTerracotta, other.accentTerracotta, t)!,
      accentTerracottaLip: Color.lerp(accentTerracottaLip, other.accentTerracottaLip, t)!,
      accentSage: Color.lerp(accentSage, other.accentSage, t)!,
      accentSageLip: Color.lerp(accentSageLip, other.accentSageLip, t)!,
      accentHoney: Color.lerp(accentHoney, other.accentHoney, t)!,
      accentHoneyLip: Color.lerp(accentHoneyLip, other.accentHoneyLip, t)!,
      accentBlush: Color.lerp(accentBlush, other.accentBlush, t)!,
      accentBlushLip: Color.lerp(accentBlushLip, other.accentBlushLip, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
    );
  }
}

extension KabarPaletteContext on BuildContext {
  KabarPalette get palette =>
      Theme.of(this).extension<KabarPalette>() ?? KabarPalette.light;
}
