import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static bool _isDark = false;
  static bool get isDark => _isDark;

  static void syncBrightness(Brightness brightness) {
    _isDark = brightness == Brightness.dark;
  }

  // Static brand constants (safe for gradients & const contexts)
  static const Color brandBlue = Color(0xFF0057A3);
  static const Color primaryDark = Color(0xFF003D75);
  static const Color primaryDeep = Color(0xFF00264A);

  // Brand colors (adaptive for high contrast on dark surfaces)
  static Color get primary => _isDark ? const Color(0xFF2D88FF) : const Color(0xFF0057A3);
  static Color get primaryButton => _isDark ? const Color(0xFF2374E1) : const Color(0xFF0057A3);
  static Color get primarySoft => _isDark ? const Color(0xFF263951) : const Color(0xFFE6F0FA);
  static Color get accent => _isDark ? const Color(0xFF45BDFF) : const Color(0xFF00A6D6);

  // Backgrounds & Surfaces
  static Color get bg => _isDark ? const Color(0xFF18191A) : const Color(0xFFF4F7FB);
  static Color get surface => _isDark ? const Color(0xFF242526) : const Color(0xFFFFFFFF);
  static Color get surfaceAlt => _isDark ? const Color(0xFF3A3B3C) : const Color(0xFFEEF3F9);
  static Color get border => _isDark ? const Color(0xFF3E4042) : const Color(0xFFE1E8F0);

  // Text
  static Color get text => _isDark ? const Color(0xFFE4E6EB) : const Color(0xFF0B1B2E);
  static Color get textMuted => _isDark ? const Color(0xFFB0B3B8) : const Color(0xFF5B6B7F);
  static Color get textFaint => _isDark ? const Color(0xFF8A8D91) : const Color(0xFF93A1B3);

  // Status Colors
  static Color get success => _isDark ? const Color(0xFF45BD62) : const Color(0xFF12A150);
  static Color get successSoft => _isDark ? const Color(0xFF1B3A27) : const Color(0xFFE3F6EB);
  static Color get successBg => _isDark ? const Color(0xFF1A2E22) : const Color(0xFFF4FBF7);
  static Color get successBorder => _isDark ? const Color(0xFF2A5A3B) : const Color(0xFFCBEBD8);

  static Color get warning => _isDark ? const Color(0xFFF7B928) : const Color(0xFFE08A00);
  static Color get warningSoft => _isDark ? const Color(0xFF3A3120) : const Color(0xFFFFF2DB);
  static Color get warningSoftStrong => _isDark ? const Color(0xFF4A3E22) : const Color(0xFFFFE6B8);
  static Color get warningBorder => _isDark ? const Color(0xFF5E4E27) : const Color(0xFFF6DDAA);

  static Color get danger => _isDark ? const Color(0xFFF3425F) : const Color(0xFFD93B3B);
  static Color get dangerSoft => _isDark ? const Color(0xFF3A2025) : const Color(0xFFFDE7E7);

  static Color get info => _isDark ? const Color(0xFF2D88FF) : const Color(0xFF2F6FED);
  static Color get infoSoft => _isDark ? const Color(0xFF263951) : const Color(0xFFE5EDFD);
  static Color get unreadBg => _isDark ? const Color(0xFF1F2E42) : const Color(0xFFF7FAFE);
  static Color get unreadBorder => _isDark ? const Color(0xFF2E4A6E) : const Color(0xFFC9DDF2);
  static Color get activeRowBg => _isDark ? const Color(0xFF263951) : const Color(0xFFF3F8FF);

  static Color get flame => _isDark ? const Color(0xFFFB923C) : const Color(0xFFE8590C);
  static Color get flameSoft => _isDark ? const Color(0xFF3A2A1E) : const Color(0xFFFFEDE0);
}

class AppRadius {
  static const double sm = 10.0;
  static const double md = 14.0;
  static const double lg = 20.0;
  static const double xl = 28.0;
  static const double pill = 999.0;
}

class AppTheme {
  static ThemeData get lightTheme => _buildTheme(Brightness.light);
  static ThemeData get darkTheme => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF18191A) : const Color(0xFFF4F7FB);
    final surface = isDark ? const Color(0xFF242526) : const Color(0xFFFFFFFF);
    final border = isDark ? const Color(0xFF3E4042) : const Color(0xFFE1E8F0);
    final text = isDark ? const Color(0xFFE4E6EB) : const Color(0xFF0B1B2E);
    final textMuted = isDark ? const Color(0xFFB0B3B8) : const Color(0xFF5B6B7F);
    final primary = isDark ? const Color(0xFF2D88FF) : const Color(0xFF0057A3);

    final baseTextTheme = GoogleFonts.outfitTextTheme(
      isDark ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: bg,
      canvasColor: surface,
      dividerColor: border,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0057A3),
        brightness: brightness,
        primary: primary,
        surface: surface,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.outfit(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        contentTextStyle: GoogleFonts.outfit(
          fontSize: 14,
          color: textMuted,
          height: 1.45,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFF3A3B3C) : const Color(0xFF0F172A),
        contentTextStyle: GoogleFonts.outfit(
          fontSize: 13.5,
          color: Colors.white,
        ),
        behavior: SnackBarBehavior.floating,
      ),
      textTheme: baseTextTheme.copyWith(
        headlineLarge: GoogleFonts.outfit(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: text,
          letterSpacing: -0.4,
        ),
        headlineMedium: GoogleFonts.outfit(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        headlineSmall: GoogleFonts.outfit(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: text,
        ),
        bodyLarge: GoogleFonts.outfit(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: text,
          height: 1.45,
        ),
        bodyMedium: GoogleFonts.outfit(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: textMuted,
        ),
        labelSmall: GoogleFonts.outfit(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
          color: textMuted,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: text),
      ),
    );
  }
}
