import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Large, high-contrast type and big touch targets throughout.
ThemeData buildAppTheme() {
  const font = 'Nunito';
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: font,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.green,
      primary: AppColors.green,
      error: AppColors.red,
      surface: AppColors.milk,
    ),
    scaffoldBackgroundColor: AppColors.milk,
  );

  const text = TextTheme(
    headlineLarge: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.ink),
    headlineMedium: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.ink),
    titleLarge: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.ink),
    titleMedium: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
    bodyLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w400, color: AppColors.ink),
    bodyMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: AppColors.ink),
    bodySmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.grey),
    labelLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
  );

  return base.copyWith(
    textTheme: base.textTheme.merge(text),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.milk,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: font, fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(60),
        textStyle: const TextStyle(fontFamily: font, fontSize: 20, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.green,
        minimumSize: const Size.fromHeight(56),
        side: const BorderSide(color: AppColors.green, width: 2),
        textStyle: const TextStyle(fontFamily: font, fontSize: 18, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.green,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w800),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.milk,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.track, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.track, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.green, width: 3),
      ),
      labelStyle: const TextStyle(fontSize: 17, color: AppColors.grey, fontWeight: FontWeight.w700),
      hintStyle: const TextStyle(color: AppColors.grey),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.card,
      indicatorColor: AppColors.greenTint,
      height: 76,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: font,
          fontSize: 14,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w700,
          color: states.contains(WidgetState.selected) ? AppColors.green : AppColors.grey,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 28,
          color: states.contains(WidgetState.selected) ? AppColors.green : AppColors.grey,
        ),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.greenDark,
      contentTextStyle: TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w700),
    ),
  );
}
