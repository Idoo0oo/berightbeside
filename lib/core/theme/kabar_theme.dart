import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'kabar_palette.dart';

class KabarTheme {
  const KabarTheme._();

  static ThemeData light() => _build(KabarPalette.light, Brightness.light);

  static ThemeData dark() => _build(KabarPalette.dark, Brightness.dark);

  static ThemeData _build(KabarPalette palette, Brightness brightness) {
    final baseTextTheme = GoogleFonts.plusJakartaSansTextTheme(
      brightness == Brightness.light
          ? ThemeData.light().textTheme
          : ThemeData.dark().textTheme,
    );

    final textTheme = baseTextTheme.copyWith(
      displaySmall: GoogleFonts.fraunces(
        fontSize: 26,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: palette.inkPrimary,
      ),
      headlineSmall: GoogleFonts.fraunces(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: palette.inkPrimary,
      ),
      titleLarge: GoogleFonts.fraunces(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: palette.inkPrimary,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: palette.inkPrimary,
      ),
      labelLarge: GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: palette.inkPrimary,
      ),
      labelSmall: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        height: 1.3,
        color: palette.inkMuted,
      ),
      bodyMedium: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.45,
        color: palette.inkPrimary,
      ),
      bodySmall: GoogleFonts.plusJakartaSans(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.4,
        color: palette.inkMuted,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: palette.bgCanvas,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: palette.accentTerracotta,
        onPrimary: palette.onAccent,
        secondary: palette.accentSage,
        onSecondary: palette.onAccent,
        tertiary: palette.accentHoney,
        onTertiary: palette.inkPrimary,
        error: brightness == Brightness.dark
            ? const Color(0xFFF08A7B)
            : const Color(0xFFB53D2E),
        onError: brightness == Brightness.dark
            ? const Color(0xFF1B1614)
            : const Color(0xFFFFFDF9),
        surface: palette.bgElevated,
        onSurface: palette.inkPrimary,
        outline: palette.borderInk,
      ),
      textTheme: textTheme,
      extensions: [palette],
      appBarTheme: AppBarTheme(
        backgroundColor: palette.bgCanvas,
        foregroundColor: palette.inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.bgElevated,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.inkPrimary,
        contentTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: palette.bgElevated,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.bgPaper,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.borderInk, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.borderInk, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.accentTerracotta, width: 1.8),
        ),
      ),
    );
  }

  static TextStyle? _cachedMonoBase;

  static TextStyle monoStamp(
    BuildContext context, {
    double fontSize = 13,
    Color? color,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    _cachedMonoBase ??= GoogleFonts.jetBrainsMono(
      height: 1.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return _cachedMonoBase!.copyWith(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? context.palette.inkPrimary,
    );
  }
}
