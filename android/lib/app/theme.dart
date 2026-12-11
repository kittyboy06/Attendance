import 'package:flutter/material.dart';

class AppColors {
  static const canvas = Color(0xFFF9FAFB);
  static const surface = Color(0xFFFFFFFF);
  static const subtleTint = Color(0xFFF4F4F5);
  static const ink = Color(0xFF18181B);
  static const muted = Color(0xFF71717A);
  static const border = Color(0xFFE4E4E7);
  static const cobalt = Color(0xFF2563EB);

  static const presentText = Color(0xFF047857);
  static const presentBg = Color(0xFFECFDF5);
  static const absentText = Color(0xFFB91C1C);
  static const absentBg = Color(0xFFFEF2F2);
  static const odText = Color(0xFFB45309);
  static const odBg = Color(0xFFFFFBEB);
}

ThemeData buildAppTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.canvas,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.cobalt,
      primary: AppColors.cobalt,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.cobalt, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.cobalt,
        foregroundColor: AppColors.surface,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}
