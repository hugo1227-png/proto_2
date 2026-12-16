import 'package:flutter/material.dart';

/// GUNDUA's single source of truth for colour, type, spacing and corner radii.
/// Keep display and interaction styles here instead of duplicating per screen.
abstract final class GunduaTheme {
  static const ink = Color(0xFF27332E);
  static const muted = Color(0xFF5C665F);
  static const accent = Color(0xFFA63F30);
  static const canvas = Color(0xFFF9F8F6);
  static const forest = Color(0xFF24574D);
  static const coralSoft = Color(0xFFFFEBE3);
  static const sage = Color(0xFFE9F0E7);
  static const sand = Color(0xFFF4E8DA);
  static const surface = Colors.white;
  static const line = Color(0xFFE3DDD6);
  static const controlLine = Color(0xFF8A8178);
  static const danger = Color(0xFF9C3029);
  static const image = Color(0xFFF0E8DF);

  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 24;
  static const double spaceXxl = 32;

  static const double pageInset = 22;
  static const double controlRadius = 14;
  static const double heroRadius = 24;
  static const double minTouch = 48;
  static const double contentMaxWidth = 720;
  static const Color rating = Color(0xFF936000);
  static const Duration feedbackDuration = Duration(milliseconds: 180);

  static double nestedRadius(double outer, double padding) =>
      (outer - padding).clamp(0.0, double.infinity).toDouble();

  static Duration motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : feedbackDuration;
  static const double cardRadius = 18;
  // For cards padded by 12 px: inner radius = 18 - 12 = 6 px.
  static const double innerRadius = 6;
  static const double sectionGap = 28;

  static const tabularNumbers = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );

  // Keep counters, prices and metadata stable even when a screen overrides
  // weight or size. Non-numeric glyphs retain the normal typeface.
  static TextTheme _withNumbers(TextTheme theme) {
    TextStyle? numeric(TextStyle? style) =>
        style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return theme.copyWith(
      displayLarge: numeric(theme.displayLarge),
      displayMedium: numeric(theme.displayMedium),
      displaySmall: numeric(theme.displaySmall),
      headlineLarge: numeric(theme.headlineLarge),
      headlineMedium: numeric(theme.headlineMedium),
      headlineSmall: numeric(theme.headlineSmall),
      titleLarge: numeric(theme.titleLarge),
      titleMedium: numeric(theme.titleMedium),
      titleSmall: numeric(theme.titleSmall),
      bodyLarge: numeric(theme.bodyLarge),
      bodyMedium: numeric(theme.bodyMedium),
      bodySmall: numeric(theme.bodySmall),
      labelLarge: numeric(theme.labelLarge),
      labelMedium: numeric(theme.labelMedium),
      labelSmall: numeric(theme.labelSmall),
    );
  }

  static ThemeData light() {
    final colors = ColorScheme.fromSeed(
      seedColor: accent,
      primary: accent,
      onPrimary: Colors.white,
      secondary: forest,
      onSecondary: Colors.white,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: muted,
      error: danger,
      onError: Colors.white,
      outline: controlLine,
      outlineVariant: line,
      brightness: Brightness.light,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(controlRadius),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: canvas,
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: canvas,
        indicatorColor: coralSoft,
      ),
      iconTheme: const IconThemeData(color: ink, size: 22),
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1),
      badgeTheme: const BadgeThemeData(
        backgroundColor: accent,
        textColor: Colors.white,
        textStyle: tabularNumbers,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: ink,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 13),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(heroRadius),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: accent),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: TextStyle(color: Colors.white, fontSize: 14),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: ink,
        textColor: ink,
        minVerticalPadding: spaceSm,
      ),
      textTheme: _withNumbers(
        const TextTheme(
          headlineLarge: TextStyle(
            fontSize: 32,
            height: 1.13,
            fontWeight: FontWeight.w700,
            letterSpacing: -.8,
            color: ink,
          ),
          headlineMedium: TextStyle(
            fontSize: 28,
            height: 1.18,
            fontWeight: FontWeight.w700,
            letterSpacing: -.5,
            color: ink,
          ),
          titleLarge: TextStyle(
            fontSize: 21,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
          titleMedium: TextStyle(
            fontSize: 16,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
          bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: ink),
          bodyMedium: TextStyle(fontSize: 14, height: 1.45, color: ink),
          bodySmall: TextStyle(fontSize: 13, height: 1.4, color: muted),
          titleSmall: TextStyle(
            fontSize: 14,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
          labelSmall: TextStyle(fontSize: 12, height: 1.3, color: muted),
          labelMedium: TextStyle(fontSize: 13, height: 1.3, color: ink),
          labelLarge: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: controlLine),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: controlLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: accent, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: coralSoft,
        checkmarkColor: accent,
        side: const BorderSide(color: controlLine),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(
          fontSize: 13,
          color: ink,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(100, 48),
          shape: shape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: controlLine),
          minimumSize: const Size(100, 48),
          shape: shape,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(100, minTouch),
          shape: shape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: accent),
      ),
    );
  }
}
