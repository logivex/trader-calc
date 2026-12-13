import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'features/calculators/calc_providers.dart';
import 'features/settings/app_settings.dart';
import 'features/shortcuts/app_shortcuts.dart';
import 'l10n/strings.dart';
import 'shell/adaptive_shell.dart';
import 'theme/app_theme.dart';
import 'widgets/digit_style.dart';

/// Locale of the chosen language ([settingsProvider]): English until the user
/// picks Persian in Settings, then Persian on every start.
final localeProvider =
    Provider<Locale>((ref) => ref.watch(settingsProvider).language.locale);

/// Strings for the current [localeProvider] value; widgets read this instead
/// of constructing [S] themselves.
final stringsProvider = Provider<S>((ref) => S(ref.watch(localeProvider)));

/// Dark until the user picks light in Settings ([settingsProvider]).
final themeModeProvider =
    Provider<ThemeMode>((ref) => ref.watch(settingsProvider).theme.mode);

class TraderCalcApp extends ConsumerWidget {
  const TraderCalcApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final s = ref.watch(stringsProvider);
    final mode = ref.watch(themeModeProvider);
    final persianDigits = ref.watch(persianDigitsProvider);
    // A changed default reaches every calculator, also those not opened yet.
    ref.watch(calcInputsRetargetProvider);
    return MaterialApp(
      title: s.appName,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('fa')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: mode,
      // Above the navigator, so every screen and overlay draws its results
      // with the chosen digits.
      builder: (context, child) => DigitStyle(
        persian: persianDigits,
        child: child ?? const SizedBox.shrink(),
      ),
      theme: buildTheme(Brightness.light, locale),
      darkTheme: buildTheme(Brightness.dark, locale),
      home: const AppShortcuts(child: AdaptiveShell()),
    );
  }
}
