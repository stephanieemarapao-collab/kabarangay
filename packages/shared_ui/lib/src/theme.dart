import 'package:flutter/material.dart';

import 'tokens.dart';

ThemeData buildKbTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: KbColors.teal600,
    primary: KbColors.teal600,
    secondary: KbColors.navy900,
    error: KbColors.error,
    surface: KbColors.card,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = base.textTheme
      .apply(bodyColor: KbColors.text, displayColor: KbColors.text);

  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(KbSpace.radiusSm),
    borderSide: const BorderSide(color: KbColors.border),
  );

  return base.copyWith(
    scaffoldBackgroundColor: KbColors.background,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: KbColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KbSpace.radius),
        side: const BorderSide(color: KbColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: KbColors.teal600, width: 1.5)),
      errorBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: KbColors.error)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: KbColors.teal600,
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KbSpace.radiusSm)),
      ),
    ),
  );
}
