import 'package:flutter/material.dart';

class AppColors {
  static const bg = Color(0xFF0B1220);
  static const surface = Color(0xFF111A2E);
  static const card = Color(0xFF16213A);
  static const border = Color(0xFF22304D);
  static const accent = Color(0xFF3B82F6);
  static const critical = Color(0xFFEF4444);
  static const high = Color(0xFFF97316);
  static const medium = Color(0xFFEAB308);
  static const low = Color(0xFF38BDF8);
  static const normal = Color(0xFF22C55E);
  static const text = Color(0xFFE5E7EB);
  static const muted = Color(0xFF94A3B8);

  static Color severity(String s) {
    switch (s) {
      case 'critical':
        return critical;
      case 'high':
        return high;
      case 'medium':
        return medium;
      default:
        return low;
    }
  }

  static const palette = <Color>[
    Color(0xFF3B82F6), Color(0xFFEF4444), Color(0xFFF97316), Color(0xFFEAB308), Color(0xFF8B5CF6),
    Color(0xFF14B8A6), Color(0xFFEC4899), Color(0xFF84CC16), Color(0xFF06B6D4), Color(0xFFA78BFA),
  ];
}

ThemeData buildTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.accent,
      surface: AppColors.surface,
      error: AppColors.critical,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      elevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.border),
      ),
    ),
    textTheme: base.textTheme.apply(bodyColor: AppColors.text, displayColor: AppColors.text),
  );
}
