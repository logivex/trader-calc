import 'package:flutter/material.dart';

import 'tokens.dart';
import 'typography.dart';

/// Theme for [brightness] and [locale]. The locale only changes typography
/// (Persian text runs 1 px larger and wraps at line height 1.7).
ThemeData buildTheme(Brightness brightness, Locale locale) {
  final c =
      brightness == Brightness.dark ? TraderColors.dark : TraderColors.light;
  final type = TraderType.forLocale(locale, c);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.neg,
    onError: c.bg,
    surface: c.surface,
    onSurface: c.text,
    outline: c.outline,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    fontFamily: Fonts.inter,
    fontFamilyFallback: Fonts.fallback,
    textTheme: TextTheme(
      displayLarge: type.display,
      displayMedium: type.display,
      displaySmall: type.display,
      headlineLarge: type.title,
      headlineMedium: type.title,
      headlineSmall: type.title,
      titleLarge: type.title,
      titleMedium: type.body,
      titleSmall: type.body,
      bodyLarge: type.body,
      bodyMedium: type.body,
      bodySmall: type.caption,
      labelLarge: type.body,
      labelMedium: type.body,
      labelSmall: type.caption,
    ),
    extensions: <ThemeExtension<dynamic>>[c, type],
    dividerColor: c.outline,
    splashFactory: NoSplash.splashFactory,
    hoverColor: c.text.withValues(alpha: 0.04),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.accent.withValues(alpha: 0.14),
      labelTextStyle: WidgetStatePropertyAll(type.caption),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: c.surface,
      indicatorColor: c.accent.withValues(alpha: 0.14),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: c.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: c.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: c.accent),
      ),
    ),
  );
}
