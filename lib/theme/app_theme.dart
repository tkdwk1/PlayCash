import 'package:flutter/material.dart';

/// PlayCash 컬러 팔레트 (기본: 화이트 모드 / 설정에서 다크 모드 전환)
class AppColors {
  AppColors._();

  static bool _isDark = false;
  static bool get isDark => _isDark;

  static void setDarkMode(bool dark) {
    _isDark = dark;
  }

  static Color get bg =>
      _isDark ? const Color(0xFF12142B) : const Color(0xFFF5F6FA);
  static Color get surface =>
      _isDark ? const Color(0xFF1C1F3D) : const Color(0xFFFFFFFF);
  static Color get surfaceHigh =>
      _isDark ? const Color(0xFF262A4F) : const Color(0xFFEEF1F7);
  static Color get border =>
      _isDark ? const Color(0xFF2E3360) : const Color(0xFFE1E5F0);
  static Color get textPrimary =>
      _isDark ? const Color(0xFFF2F3FA) : const Color(0xFF15192E);
  static Color get textSecondary =>
      _isDark ? const Color(0xFF9BA0C4) : const Color(0xFF646C87);

  static Color get coral =>
      _isDark ? const Color(0xFFF07A6E) : const Color(0xFFE05246);
  static Color get blue =>
      _isDark ? const Color(0xFF7A9BFF) : const Color(0xFF3E63DD);
  static Color get purple =>
      _isDark ? const Color(0xFFB184F0) : const Color(0xFF7C4DFF);
  static Color get orange =>
      _isDark ? const Color(0xFFF0954A) : const Color(0xFFE67E22);
  static Color get teal =>
      _isDark ? const Color(0xFF3CC9A5) : const Color(0xFF0FA983);
  static Color get gold =>
      _isDark ? const Color(0xFFFFC94D) : const Color(0xFFD99100);
}

ThemeData buildTheme({bool dark = false}) {
  AppColors.setDarkMode(dark);
  final brightness = dark ? Brightness.dark : Brightness.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.blue,
      brightness: brightness,
      surface: AppColors.surface,
      primary: AppColors.blue,
      secondary: AppColors.teal,
    ),
  );
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: AppColors.textPrimary,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: dark ? 0 : 0.5,
      shadowColor: dark ? Colors.transparent : Colors.black.withValues(alpha: 0.06),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.blue.withValues(alpha: dark ? 0.22 : 0.14),
      labelTextStyle: WidgetStateProperty.all(
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        disabledBackgroundColor: AppColors.surfaceHigh,
        disabledForegroundColor: AppColors.textSecondary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        foregroundColor: AppColors.textPrimary,
        side: BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.blue,
      unselectedLabelColor: AppColors.textSecondary,
      indicatorColor: AppColors.blue,
      labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide(color: AppColors.border),
      backgroundColor: AppColors.surface,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    dividerColor: AppColors.border,
  );
}
