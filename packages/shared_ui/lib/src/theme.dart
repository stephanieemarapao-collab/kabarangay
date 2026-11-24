import 'package:flutter/material.dart';

import 'tokens.dart';

/// The KaBarangay theme: every Material component styled once here, so all
/// screens on Android and the website share one look.
ThemeData buildKbTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: KbColors.teal600,
    primary: KbColors.teal600,
    onPrimary: Colors.white,
    secondary: KbColors.navy900,
    onSecondary: Colors.white,
    error: KbColors.error,
    surface: KbColors.card,
    onSurface: KbColors.text,
    surfaceTint: Colors.transparent,
    outline: KbColors.borderStrong,
    outlineVariant: KbColors.border,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final t = base.textTheme.apply(bodyColor: KbColors.text, displayColor: KbColors.text);

  TextStyle? s(TextStyle? x, double size, FontWeight w, {double ls = 0, double h = 1.3}) =>
      x?.copyWith(fontSize: size, fontWeight: w, letterSpacing: ls, height: h);

  final text = t.copyWith(
    displaySmall: s(t.displaySmall, 34, FontWeight.w800, ls: -0.6, h: 1.15),
    headlineLarge: s(t.headlineLarge, 30, FontWeight.w800, ls: -0.5, h: 1.2),
    headlineMedium: s(t.headlineMedium, 26, FontWeight.w800, ls: -0.4, h: 1.2),
    headlineSmall: s(t.headlineSmall, 22, FontWeight.w800, ls: -0.3, h: 1.25),
    titleLarge: s(t.titleLarge, 19, FontWeight.w700, ls: -0.2),
    titleMedium: s(t.titleMedium, 16, FontWeight.w700),
    titleSmall: s(t.titleSmall, 14, FontWeight.w700),
    bodyLarge: s(t.bodyLarge, 16, FontWeight.w400, h: 1.5),
    bodyMedium: s(t.bodyMedium, 14.5, FontWeight.w400, h: 1.5),
    bodySmall: s(t.bodySmall, 12.5, FontWeight.w400, h: 1.4)?.copyWith(color: KbColors.textMuted),
    labelLarge: s(t.labelLarge, 15, FontWeight.w700),
    labelMedium: s(t.labelMedium, 13, FontWeight.w600),
  );

  final radiusSm = BorderRadius.circular(KbSpace.radiusSm);
  final inputBorder = OutlineInputBorder(
    borderRadius: radiusSm,
    borderSide: const BorderSide(color: KbColors.borderStrong),
  );
  const buttonText = TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, letterSpacing: 0.1);

  return base.copyWith(
    scaffoldBackgroundColor: KbColors.background,
    textTheme: text,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: KbColors.navy900,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: Colors.white),
      toolbarHeight: 64,
    ),
    cardTheme: CardThemeData(
      color: KbColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KbSpace.radius),
        side: const BorderSide(color: KbColors.border),
      ),
    ),
    dividerTheme: const DividerThemeData(color: KbColors.border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: const TextStyle(color: KbColors.textFaint),
      labelStyle: const TextStyle(color: KbColors.textMuted),
      prefixIconColor: KbColors.textMuted,
      suffixIconColor: KbColors.textMuted,
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(
          borderSide: const BorderSide(color: KbColors.teal600, width: 2)),
      errorBorder: inputBorder.copyWith(borderSide: const BorderSide(color: KbColors.error)),
      focusedErrorBorder:
          inputBorder.copyWith(borderSide: const BorderSide(color: KbColors.error, width: 2)),
      errorStyle: const TextStyle(color: KbColors.error, fontWeight: FontWeight.w500),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: KbColors.teal600,
        foregroundColor: Colors.white,
        disabledBackgroundColor: KbColors.border,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: buttonText,
        shape: RoundedRectangleBorder(borderRadius: radiusSm),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: KbColors.text,
        side: const BorderSide(color: KbColors.borderStrong),
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: buttonText,
        shape: RoundedRectangleBorder(borderRadius: radiusSm),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: KbColors.teal700,
        textStyle: buttonText.copyWith(fontSize: 14.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KbSpace.radiusXs)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KbSpace.radiusXs)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 70,
      indicatorColor: KbColors.teal50,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelTextStyle: WidgetStateProperty.resolveWith((st) => TextStyle(
            fontSize: 12,
            fontWeight: st.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: st.contains(WidgetState.selected) ? KbColors.teal700 : KbColors.textMuted,
          )),
      iconTheme: WidgetStateProperty.resolveWith((st) => IconThemeData(
            size: 24,
            color: st.contains(WidgetState.selected) ? KbColors.teal700 : KbColors.textMuted,
          )),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KbSpace.radiusLg)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium?.copyWith(color: KbColors.textMuted),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: KbColors.navy900,
      contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: radiusSm),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: KbColors.textMuted,
      titleTextStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: KbColors.text),
      subtitleTextStyle: TextStyle(fontSize: 13, color: KbColors.textMuted),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? KbColors.teal600 : null),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? KbColors.teal600 : null),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: KbColors.teal600,
      linearTrackColor: KbColors.teal50,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: KbColors.navy900, borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12.5),
      waitDuration: const Duration(milliseconds: 400),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: KbColors.surfaceAlt,
      selectedColor: KbColors.teal50,
      side: const BorderSide(color: KbColors.border),
      labelStyle: const TextStyle(fontWeight: FontWeight.w600, color: KbColors.text),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
    badgeTheme: const BadgeThemeData(backgroundColor: KbColors.error, textColor: Colors.white),
    drawerTheme: const DrawerThemeData(backgroundColor: KbColors.navy900),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: KbColors.teal600,
      selectionColor: Color(0x3316B8AE),
      selectionHandleColor: KbColors.teal600,
    ),
  );
}
