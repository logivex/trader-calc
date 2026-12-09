import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Keys of the key-value store.
abstract final class SettingKeys {
  static const language = 'language';
  static const theme = 'theme';
}

/// The persisted settings of this phase.
@immutable
class AppSettings {
  const AppSettings({
    this.language = AppLanguage.en,
    this.theme = AppTheme.dark,
  });

  final AppLanguage language;
  final AppTheme theme;

  /// Reads the settings from [store]; every missing or unknown value falls
  /// back to its default.
  factory AppSettings.load(KeyValueStore store) => AppSettings(
        language: AppLanguage.parse(store.readString(SettingKeys.language)),
        theme: AppTheme.parse(store.readString(SettingKeys.theme)),
      );

  AppSettings copyWith({AppLanguage? language, AppTheme? theme}) => AppSettings(
        language: language ?? this.language,
        theme: theme ?? this.theme,
      );

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.language == language &&
      other.theme == theme;

  @override
  int get hashCode => Object.hash(language, theme);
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
}

final settingsProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);
