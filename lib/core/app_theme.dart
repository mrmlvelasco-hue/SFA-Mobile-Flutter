import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Fonts bundled in assets/fonts (no download at runtime -- the app works offline).
class AppFonts {
  AppFonts._();
  static const String body = 'Inter';
  static const String display = 'SpaceGrotesk';
}

/// Text styles from the mockups: Space Grotesk for titles and figures, Inter for the rest.
class AppText {
  AppText._();

  static TextStyle display(double size, {Color color = AppColors.text, FontWeight weight = FontWeight.w700}) =>
      TextStyle(fontFamily: AppFonts.display, fontSize: size, fontWeight: weight, color: color, height: 1.15);

  static const TextStyle label = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textLabel);
  static const TextStyle caption = TextStyle(fontSize: 12, color: AppColors.textSecondary);
  static const TextStyle small = TextStyle(fontSize: 11, color: AppColors.textSecondary);
  static const TextStyle body = TextStyle(fontSize: 14, color: AppColors.text);
  static const TextStyle strong = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text);
  static const TextStyle section = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textLabel);
}

class AppTheme {
  AppTheme._();

  static final RoundedRectangleBorder _buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  static const TextStyle _buttonText = TextStyle(fontFamily: AppFonts.body, fontSize: 15, fontWeight: FontWeight.w700);

  static OutlineInputBorder _input(Color color, [double width = 1.5]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.navy,
      error: AppColors.danger,
      surface: AppColors.surface,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: AppFonts.body,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      dividerColor: AppColors.border,
      dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 24),
      textTheme: const TextTheme(
        headlineSmall: TextStyle(fontFamily: AppFonts.display, fontWeight: FontWeight.w700, color: AppColors.text),
        titleLarge: TextStyle(fontFamily: AppFonts.display, fontWeight: FontWeight.w700, fontSize: 20, color: AppColors.text),
        titleMedium: TextStyle(fontWeight: FontWeight.w600, color: AppColors.text),
        bodyMedium: TextStyle(color: AppColors.text),
        bodySmall: TextStyle(color: AppColors.textSecondary),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            fontFamily: AppFonts.display, fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text),
        shape: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w400),
        labelStyle: const TextStyle(color: AppColors.textLabel),
        border: _input(AppColors.inputBorder),
        enabledBorder: _input(AppColors.inputBorder),
        focusedBorder: _input(AppColors.primary),
        errorBorder: _input(AppColors.danger),
        focusedErrorBorder: _input(AppColors.danger),
        disabledBorder: _input(AppColors.border),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.neutralBg,
          disabledForegroundColor: AppColors.textSecondary,
          minimumSize: const Size(64, 52),
          shape: _buttonShape,
          textStyle: _buttonText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(54),
          shape: _buttonShape,
          textStyle: _buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textBody,
          backgroundColor: AppColors.surface,
          minimumSize: const Size(64, 52),
          side: const BorderSide(color: AppColors.inputBorder, width: 1.5),
          shape: _buttonShape,
          textStyle: _buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: const TextStyle(fontFamily: AppFonts.body, fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
          side: const WidgetStatePropertyAll(BorderSide(color: AppColors.inputBorder)),
          backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? AppColors.primary : AppColors.surface),
          foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.textBody),
          textStyle: const WidgetStatePropertyAll(
              TextStyle(fontFamily: AppFonts.body, fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.tint,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 11,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? AppColors.primary : AppColors.textSecondary,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) =>
            IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.primary : AppColors.textSecondary)),
      ),
      listTileTheme: const ListTileThemeData(iconColor: AppColors.primary),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.primary : null),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary, linearTrackColor: AppColors.track),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titleTextStyle: const TextStyle(
            fontFamily: AppFonts.display, fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text),
      ),
    );
  }
}
