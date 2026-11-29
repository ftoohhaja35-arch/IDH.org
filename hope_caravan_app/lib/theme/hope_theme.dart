import 'package:flutter/material.dart';

import '../models/settings.dart';

Color colorFromHex(String hex, {Color fallback = HopeColors.blue}) {
  final normalized = normalizeHex(hex);
  if (normalized.isEmpty) return fallback;
  final value = int.parse(normalized.substring(1), radix: 16);
  return Color(0xFF000000 | value);
}

class HopeColors {
  static const blue = Color(0xFF0D47A1);
  static const blueDark = Color(0xFF082E6B);
  static const blueSoft = Color(0xFFE8F0FE);
  static const green = Color(0xFF00A651);
  static const greenDark = Color(0xFF007A3D);
  static const gold = Color(0xFFE6A817);
  static const red = Color(0xFFC62828);
  static const yellow = Color(0xFFF9A825);
  static const bg = Color(0xFFF4F7FB);
  static const ink = Color(0xFF10243E);
  static const muted = Color(0xFF5C6B80);
  static const line = Color(0xFFD5DEEA);
}

class HopeTheme {
  static ThemeData light({
    Color primary = HopeColors.blue,
    Color secondary = HopeColors.green,
  }) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: HopeColors.bg,
      colorScheme: ColorScheme.light(
        primary: primary,
        onPrimary: Colors.white,
        secondary: secondary,
        onSecondary: Colors.white,
        surface: Colors.white,
        error: HopeColors.red,
      ),
      fontFamily: 'Cairo',
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        fontFamily: 'Cairo',
        bodyColor: HopeColors.ink,
        displayColor: HopeColors.ink,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: primary,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.white,
      ),
      dividerColor: HopeColors.line,
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: HopeColors.line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: HopeColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: HopeColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: secondary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        selectedColor: primary,
        checkmarkColor: Colors.white,
        labelStyle: const TextStyle(fontFamily: 'Cairo'),
        side: const BorderSide(color: HopeColors.line),
      ),
    );
  }
}
