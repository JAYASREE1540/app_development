import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// MARG palette — pitch-black surfaces with vivid emerald green accents
/// and a traffic-control signal system.
class AppColors {
  // Surfaces (deep black with subtle emerald undertone)
  static const asphalt900 = Color(0xFF050806);
  static const asphalt800 = Color(0xFF0B110E);
  static const asphalt700 = Color(0xFF111B16);
  static const asphalt600 = Color(0xFF1B2E24);

  // Signal system
  static const safe = Color(0xFF1FD17E);
  static const emeraldDark = Color(0xFF0C2A1C);
  static const caution = Color(0xFFF5A524);
  static const danger = Color(0xFFE5484D);

  // Lane marking (the signature motif)
  static const lane = Color(0xFFF2C94C);

  // Text
  static const chalk = Color(0xFFEBF5F0);
  static const muted = Color(0xFF839E90);
  static const faint = Color(0xFF4F695C);
}

class AppTheme {
  AppTheme._();

  /// Display face — Overpass descends from Highway Gothic, the typeface used
  /// on real road signage. Headers literally speak in road language.
  static TextStyle display(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color color = AppColors.chalk,
    double spacing = 0,
  }) =>
      GoogleFonts.overpass(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        height: 1.15,
      );

  static TextStyle body(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.chalk,
    double height = 1.45,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
      );

  /// Telemetry face — fixed-width so live numbers don't jitter while driving.
  static TextStyle data(
    double size, {
    FontWeight weight = FontWeight.w600,
    Color color = AppColors.chalk,
    double spacing = -0.5,
  }) =>
      GoogleFonts.jetBrainsMono(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        height: 1.1,
      );

  /// Small uppercase signage label used above sections.
  static TextStyle eyebrow({Color color = AppColors.muted}) =>
      GoogleFonts.overpass(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: 1.6,
      );

  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.asphalt900,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.safe,
        secondary: AppColors.caution,
        error: AppColors.danger,
        surface: AppColors.asphalt800,
        onSurface: AppColors.chalk,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.asphalt900,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: AppColors.chalk),
        titleTextStyle: display(19, weight: FontWeight.w700),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.asphalt600,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.asphalt600,
        contentTextStyle: body(14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.asphalt800,
      ),
    );
  }

  /// Standard card surface used across every screen.
  static BoxDecoration panel({Color? border, double radius = 16}) =>
      BoxDecoration(
        color: AppColors.asphalt800,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border ?? AppColors.asphalt600),
      );
}
