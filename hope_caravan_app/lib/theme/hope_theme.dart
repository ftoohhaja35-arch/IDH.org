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

  static const navy = Color(0xFF071422);
  static const navyCard = Color(0xFF12263C);
  static const navyField = Color(0xFF1A314C);
  static const inkOnDark = Color(0xFFE7EEF6);
  static const mutedOnDark = Color(0xFFB7C3D4);
  static const lineOnDark = Color(0xFF3D5678);
  static const blueOnDark = Color(0xFF8EB6FF);
  static const greenOnDark = Color(0xFF3DDC84);
}

bool hopeIsDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

Color hopeInk(BuildContext context) => hopeIsDark(context) ? HopeColors.inkOnDark : HopeColors.ink;

Color hopeMuted(BuildContext context) => hopeIsDark(context) ? HopeColors.mutedOnDark : HopeColors.muted;

Color hopeLine(BuildContext context) => hopeIsDark(context) ? HopeColors.lineOnDark : HopeColors.line;

Color hopeSurface(BuildContext context) => Theme.of(context).colorScheme.surface;

/// Header blue that stays dark enough for white title text, including a light partner brand.
Color hopeHeaderColor(Color brand) {
  if (ThemeData.estimateBrightnessForColor(brand) == Brightness.dark) return brand;
  return Color.lerp(brand, HopeColors.blueDark, 0.62) ?? HopeColors.blueDark;
}

class HopeTheme {
  static ThemeData light({
    Color primary = HopeColors.blue,
    Color secondary = HopeColors.green,
  }) {
    return _theme(
      brightness: Brightness.light,
      primary: primary,
      onPrimary: Colors.white,
      secondary: secondary,
      onSecondary: Colors.white,
      surface: Colors.white,
      scaffold: HopeColors.bg,
      ink: HopeColors.ink,
      muted: HopeColors.muted,
      line: HopeColors.line,
      field: Colors.white,
      chip: const Color(0xFFE7EEF6),
      nav: Colors.white,
    );
  }

  static ThemeData dark({
    Color primary = HopeColors.blueOnDark,
    Color secondary = HopeColors.greenOnDark,
  }) {
    return _theme(
      brightness: Brightness.dark,
      primary: primary,
      onPrimary: const Color(0xFF041226),
      secondary: secondary,
      onSecondary: const Color(0xFF04210F),
      surface: HopeColors.navyCard,
      scaffold: HopeColors.navy,
      ink: HopeColors.inkOnDark,
      muted: HopeColors.mutedOnDark,
      line: HopeColors.lineOnDark,
      field: HopeColors.navyField,
      chip: const Color(0xFF1E3A5F),
      nav: const Color(0xFF0D1C30),
    );
  }

  static ThemeData _theme({
    required Brightness brightness,
    required Color primary,
    required Color onPrimary,
    required Color secondary,
    required Color onSecondary,
    required Color surface,
    required Color scaffold,
    required Color ink,
    required Color muted,
    required Color line,
    required Color field,
    required Color chip,
    required Color nav,
  }) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: scaffold,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primary,
        onPrimary: onPrimary,
        secondary: secondary,
        onSecondary: onSecondary,
        error: HopeColors.red,
        onError: Colors.white,
        surface: surface,
        onSurface: ink,
      ),
      fontFamily: 'Cairo',
    );
    final label = TextStyle(fontFamily: 'Cairo', color: ink, fontWeight: FontWeight.w700);
    return base.copyWith(
      textTheme: base.textTheme.apply(
        fontFamily: 'Cairo',
        bodyColor: ink,
        displayColor: ink,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: primary,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: surface,
      ),
      dividerColor: line,
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        surfaceTintColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: field,
        labelStyle: TextStyle(color: muted, fontFamily: 'Cairo'),
        hintStyle: TextStyle(color: muted, fontFamily: 'Cairo'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: secondary,
          foregroundColor: onSecondary,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: chip,
        selectedColor: primary,
        disabledColor: chip,
        checkmarkColor: onPrimary,
        labelStyle: label,
        secondaryLabelStyle: TextStyle(fontFamily: 'Cairo', color: onPrimary, fontWeight: FontWeight.w700),
        side: BorderSide(color: line),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: nav,
        indicatorColor: secondary.withValues(alpha: 0.22),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? primary : muted);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w700,
            fontSize: 12,
            color: selected ? primary : muted,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: brightness == Brightness.dark ? HopeColors.navyField : HopeColors.ink,
        contentTextStyle: const TextStyle(fontFamily: 'Cairo', color: Colors.white),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
