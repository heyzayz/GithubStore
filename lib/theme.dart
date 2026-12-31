import 'package:flutter/material.dart';

/// 应用配色：参考 GitTrove 浅色渐变风格（淡紫蓝背景 + 白色卡片）。
class AppTheme {
  static const String appVersion = '1.0.0';
  static const Color primary = Color(0xFF4F6BED);
  static const Color primaryDark = Color(0xFF3A52C9);
  static const Color bgStart = Color(0xFFEEF1FB);
  static const Color bgEnd = Color(0xFFF6F8FF);
  static const Color cardBg = Colors.white;
  static const Color textPrimary = Color(0xFF1C2333);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color border = Color(0xFFE5E9F2);

  static const String fontFamily = 'DouyinMei';

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: bgStart,
      cardColor: cardBg,
      fontFamily: fontFamily,
    );
    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        titleLarge: const TextStyle(
          fontFamily: fontFamily,
          color: textPrimary,
          fontWeight: FontWeight.bold,
          fontSize: 22,
        ),
        titleMedium: const TextStyle(
          fontFamily: fontFamily,
          color: textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
        titleSmall: const TextStyle(
          fontFamily: fontFamily,
          color: textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        bodyMedium: const TextStyle(
            fontFamily: fontFamily, color: textSecondary, fontSize: 13),
        bodySmall: const TextStyle(
            fontFamily: fontFamily, color: textSecondary, fontSize: 11),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
      ),
    );
  }
}
