import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import 'key_value_store.dart';

/// Interface language. English is the default on first run, whatever the
/// system language is (docs/DESIGN.md section 10, rule 8).
enum AppLanguage {
  en(Locale('en')),
  fa(Locale('fa'));

  const AppLanguage(this.locale);

  final Locale locale;

  /// Stored text of the choice.
  String get code => name;

  /// The language stored as [code]; anything else (missing, empty, another
  /// case, a language the app does not have) is the default, English.
  static AppLanguage parse(String? code) => switch (code) {
        'fa' => AppLanguage.fa,
        _ => AppLanguage.en,
      };
}

/// Colour theme. Dark is the default. There is no "follow the system" choice:
/// the Python app has none and the phase asks for dark / light only.
enum AppTheme {
  dark(ThemeMode.dark),
  light(ThemeMode.light);

  const AppTheme(this.mode);

  final ThemeMode mode;

  /// Stored text of the choice.
  String get code => name;

  /// The theme stored as [code]; anything else is the default, dark.
  static AppTheme parse(String? code) => switch (code) {
        'light' => AppTheme.light,
        _ => AppTheme.dark,
      };
}

/// The four calculator defaults of the Python Settings page (`DEFAULTS`):
/// fee, leverage, risk and maintenance margin. They are the fields of the
/// core [Settings].
enum CalcDefault {
  fee,
  lev,
  risk,
  mmr;

  /// Key of this default in the key-value store.
  String get storageKey => 'default_$name';

  /// This default's value in [s].
  double read(Settings s) => switch (this) {
        CalcDefault.fee => s.fee,
        CalcDefault.lev => s.lev,
        CalcDefault.risk => s.risk,
        CalcDefault.mmr => s.mmr,
      };

  /// [s] with this default set to [x].
  Settings apply(Settings s, double x) => switch (this) {
        CalcDefault.fee => s.copyWith(fee: x),
        CalcDefault.lev => s.copyWith(lev: x),
        CalcDefault.risk => s.copyWith(risk: x),
        CalcDefault.mmr => s.copyWith(mmr: x),
      };
}

/// The value a user's [text] sets for [key], or `null` when it is ignored.
///
/// Same acceptance rules as Python `SettingsPage.changed`: text that does not
/// parse (core [parseNumber], which also rejects non-finite numbers) and
/// blank text are ignored, and so are negative values, a leverage below 1 and
/// a maintenance margin of 50 or more.
double? acceptDefault(CalcDefault key, String text) {
  double? x;
  try {
    x = parseNumber(text);
  } on FormatException {
    return null;
  }
  if (x == null ||
      x < 0 ||
      (key == CalcDefault.lev && x < 1) ||
      (key == CalcDefault.mmr && x >= 50)) {
    return null;
  }
  return x;
}

/// Keys of the key-value store.
abstract final class SettingKeys {
  static const language = 'language';
  static const theme = 'theme';
  static const persianDigits = 'persian_digits';
}

/// Stored text of the Persian digits switch.
String persianDigitsCode(bool on) => on ? 'true' : 'false';

/// The switch stored as [code]; anything but `true` (missing, empty, another
/// case) is the default, off.
bool parsePersianDigits(String? code) => code == 'true';

/// The persisted settings: language, theme, Persian digits and the calculator
/// defaults.
@immutable
class AppSettings {
  const AppSettings({
    this.language = AppLanguage.en,
    this.theme = AppTheme.dark,
    this.persianDigits = false,
    this.defaults = const Settings(),
  });

  final AppLanguage language;
  final AppTheme theme;

  /// Results are drawn with Persian digits (docs/DESIGN.md section 4, rule 8).
  /// Independent of the language; inputs, copied text and stored values are
  /// never affected.
  final bool persianDigits;

  /// Fee, leverage, risk and maintenance margin for new calculations.
  final Settings defaults;

  /// Reads the settings from [store]; every missing or unknown value falls
  /// back to its default. A stored default must pass [acceptDefault], so a
  /// damaged or hand-edited value never reaches a calculator.
  factory AppSettings.load(KeyValueStore store) {
    var defaults = const Settings();
    for (final key in CalcDefault.values) {
      final x = acceptDefault(key, store.readString(key.storageKey) ?? '');
      if (x != null) defaults = key.apply(defaults, x);
    }
    return AppSettings(
      language: AppLanguage.parse(store.readString(SettingKeys.language)),
      theme: AppTheme.parse(store.readString(SettingKeys.theme)),
      persianDigits:
          parsePersianDigits(store.readString(SettingKeys.persianDigits)),
      defaults: defaults,
    );
  }

  AppSettings copyWith({
    AppLanguage? language,
    AppTheme? theme,
    bool? persianDigits,
    Settings? defaults,
  }) =>
      AppSettings(
        language: language ?? this.language,
        theme: theme ?? this.theme,
        persianDigits: persianDigits ?? this.persianDigits,
        defaults: defaults ?? this.defaults,
      );

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.language == language &&
      other.theme == theme &&
      other.persianDigits == persianDigits &&
      other.defaults.fee == defaults.fee &&
      other.defaults.lev == defaults.lev &&
      other.defaults.risk == defaults.risk &&
      other.defaults.mmr == defaults.mmr;

  @override
  int get hashCode => Object.hash(
        language,
        theme,
        persianDigits,
        defaults.fee,
        defaults.lev,
        defaults.risk,
        defaults.mmr,
      );
}

/// The store behind the settings. In memory unless `main` overrides it with
/// the platform store, so tests need no setup.
final keyValueStoreProvider =
    Provider<KeyValueStore>((ref) => MemoryKeyValueStore());

/// Holds the settings. A change updates the state at once (the app rebuilds
/// in the same frame) and is written to the store right after.
class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => AppSettings.load(ref.read(keyValueStoreProvider));

  void setLanguage(AppLanguage language) {
    if (language == state.language) return;
    state = state.copyWith(language: language);
    ref
        .read(keyValueStoreProvider)
        .writeString(SettingKeys.language, language.code);
  }

  void setTheme(AppTheme theme) {
    if (theme == state.theme) return;
    state = state.copyWith(theme: theme);
    ref.read(keyValueStoreProvider).writeString(SettingKeys.theme, theme.code);
  }

  void setPersianDigits(bool on) {
    if (on == state.persianDigits) return;
    state = state.copyWith(persianDigits: on);
    ref
        .read(keyValueStoreProvider)
        .writeString(SettingKeys.persianDigits, persianDigitsCode(on));
  }

  /// Applies what the user typed for the default [key], like Python
  /// `changed()`: text that [acceptDefault] ignores changes nothing (the last
  /// valid value stays), an unchanged value writes nothing, and anything else
  /// updates the state at once and is saved. Called on every edit.
  void setDefault(CalcDefault key, String text) {
    final x = acceptDefault(key, text);
    if (x == null || x == key.read(state.defaults)) return;
    state = state.copyWith(defaults: key.apply(state.defaults, x));
    // Dart's shortest round-trip text; read back by core parseNumber.
    ref.read(keyValueStoreProvider).writeString(key.storageKey, x.toString());
  }
}

final settingsProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

/// Whether results are drawn with Persian digits ([AppSettings.persianDigits]).
final persianDigitsProvider = Provider<bool>(
  (ref) => ref.watch(settingsProvider.select((s) => s.persianDigits)),
);

/// The core [Settings] for the calculators: fee, leverage, risk and
/// maintenance margin from [settingsProvider]. Passed to every calculator
/// (`CalcFn(input, Settings)`) and used to pre-fill their inputs.
final calcDefaultsProvider = Provider<Settings>(
  (ref) => ref.watch(settingsProvider.select((s) => s.defaults)),
);
