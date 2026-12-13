import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';
import 'package:trader_calc_app/features/settings/settings_screen.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/shell/bottom_nav.dart';
import 'package:trader_calc_app/shell/nav_rail.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/metrics.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_calc_app/widgets/widgets.dart';

const _en = S(Locale('en'));
const _fa = S(Locale('fa'));
const _widths = [360.0, 1280.0];

/// A fake store that records every write, in order.
class _SpyStore extends MemoryKeyValueStore {
  final List<String> writes = [];

  @override
  Future<void> writeString(String key, String value) {
    writes.add('$key=$value');
    return super.writeString(key, value);
  }
}

ProviderContainer _container(KeyValueStore store) {
  final c = ProviderContainer(
    overrides: [keyValueStoreProvider.overrideWithValue(store)],
  );
  addTearDown(c.dispose);
  return c;
}

Future<void> _pump(
  WidgetTester tester,
  KeyValueStore store, {
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [keyValueStoreProvider.overrideWithValue(store)],
      child: const TraderCalcApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens Settings through the navigation of the current layout.
Future<void> _openSettings(WidgetTester tester, S s, double width) async {
  final label = width < 840 ? s.navShortSettings : s.navSettings;
  await tester.tap(find.widgetWithText(NavTarget, label));
  await tester.pumpAndSettle();
}

TextDirection _direction(WidgetTester tester) =>
    Directionality.of(tester.element(find.byType(SettingsScreen)));

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(SettingsScreen))).brightness;

void main() {
  group('defaults', () {
    test('an empty store gives English and dark', () {
      final settings = AppSettings.load(MemoryKeyValueStore());
      expect(settings.language, AppLanguage.en);
      expect(settings.theme, AppTheme.dark);
      expect(const AppSettings(), settings);
    });

    test('the providers read the defaults', () {
      final c = _container(MemoryKeyValueStore());
      expect(c.read(settingsProvider), const AppSettings());
      expect(c.read(localeProvider), const Locale('en'));
      expect(c.read(themeModeProvider), ThemeMode.dark);
    });

    test('reading the defaults writes nothing', () {
      final store = _SpyStore();
      final c = _container(store);
      c.read(settingsProvider);
      expect(store.writes, isEmpty);
    });

    testWidgets('English and dark on first run, whatever the system language',
        (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('fa', 'IR')];
      tester.platformDispatcher.localeTestValue = const Locale('fa', 'IR');
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);

      await _pump(tester, MemoryKeyValueStore());

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.locale, const Locale('en'));
      expect(app.themeMode, ThemeMode.dark);
      expect(find.text('Quick P/L'), findsWidgets);
      expect(
        Directionality.of(tester.element(find.byType(Scaffold))),
        TextDirection.ltr,
      );
    });
  });

  group('persistence with a fake store', () {
    test('a change is written under its own key', () {
      final store = _SpyStore();
      final c = _container(store);
      final settings = c.read(settingsProvider.notifier);

      settings.setLanguage(AppLanguage.fa);
      settings.setTheme(AppTheme.light);

      expect(store.data, {'language': 'fa', 'theme': 'light'});
      expect(c.read(localeProvider), const Locale('fa'));
      expect(c.read(themeModeProvider), ThemeMode.light);
    });

    test('choosing the current value writes nothing', () {
      final store = _SpyStore();
      final c = _container(store);
      final settings = c.read(settingsProvider.notifier);

      settings.setLanguage(AppLanguage.en);
      settings.setTheme(AppTheme.dark);

      expect(store.writes, isEmpty);
    });

    test('a new session over the same store restores the choices', () {
      final store = MemoryKeyValueStore();
      final first = _container(store);
      first.read(settingsProvider.notifier)
        ..setLanguage(AppLanguage.fa)
        ..setTheme(AppTheme.light);

      final second = _container(store);
      expect(
        second.read(settingsProvider),
        const AppSettings(language: AppLanguage.fa, theme: AppTheme.light),
      );
      expect(second.read(localeProvider), const Locale('fa'));
    });

    test('switching back is saved too', () {
      final store = MemoryKeyValueStore();
      final c = _container(store);
      final settings = c.read(settingsProvider.notifier);
      settings.setLanguage(AppLanguage.fa);
      settings.setLanguage(AppLanguage.en);

      expect(_container(store).read(settingsProvider).language, AppLanguage.en);
    });

    test('one setting does not touch the other', () {
      final store = MemoryKeyValueStore({'language': 'fa'});
      final c = _container(store);
      c.read(settingsProvider.notifier).setTheme(AppTheme.light);

      expect(store.data, {'language': 'fa', 'theme': 'light'});
    });
  });

  group('corrupt values fall back to the defaults', () {
    const badLanguages = ['', ' ', 'FA', 'fa ', 'de', 'persian', 'null', '1'];
    for (final bad in badLanguages) {
      test('language "$bad" is English', () {
        final store = MemoryKeyValueStore({'language': bad});
        expect(AppSettings.load(store).language, AppLanguage.en);
      });
    }

    const badThemes = ['', 'Light', 'LIGHT', 'light ', 'system', 'blue', '0'];
    for (final bad in badThemes) {
      test('theme "$bad" is dark', () {
        final store = MemoryKeyValueStore({'theme': bad});
        expect(AppSettings.load(store).theme, AppTheme.dark);
      });
    }

    test('a bad value does not spoil the good one next to it', () {
      final store = MemoryKeyValueStore({'language': 'fa', 'theme': 'blue'});
      final settings = AppSettings.load(store);
      expect(settings.language, AppLanguage.fa);
      expect(settings.theme, AppTheme.dark);
    });

    test('the stored text of every choice parses back to itself', () {
      for (final l in AppLanguage.values) {
        expect(AppLanguage.parse(l.code), l);
      }
      for (final t in AppTheme.values) {
        expect(AppTheme.parse(t.code), t);
      }
      expect(AppLanguage.parse(null), AppLanguage.en);
      expect(AppTheme.parse(null), AppTheme.dark);
    });

    testWidgets('the app starts in English and dark on corrupt values',
        (tester) async {
      await _pump(
        tester,
        MemoryKeyValueStore({'language': 'xx', 'theme': 'blue'}),
      );

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.locale, const Locale('en'));
      expect(app.themeMode, ThemeMode.dark);
    });
  });

  group('platform store (shared_preferences)', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('values written by one session are read by the next', () async {
      SharedPreferences.setMockInitialValues({});
      final first = await SharedPreferencesStore.open();
      expect(first.readString('language'), isNull);
      await first.writeString('language', 'fa');
      await first.writeString('theme', 'light');

      // The next start opens the store again.
      final second = await SharedPreferencesStore.open();
      expect(AppSettings.load(second).language, AppLanguage.fa);
      expect(AppSettings.load(second).theme, AppTheme.light);
    });

    test('a value of the wrong kind reads as missing, not as a crash',
        () async {
      SharedPreferences.setMockInitialValues({'language': 5, 'theme': true});
      final store = await SharedPreferencesStore.open();

      expect(store.readString('language'), isNull);
      expect(store.readString('theme'), isNull);
      final settings = AppSettings.load(store);
      expect(settings.language, AppLanguage.en);
      expect(settings.theme, AppTheme.dark);
    });
  });

  group('settings screen', () {
    testWidgets('shows both rows with the defaults selected (en)',
        (tester) async {
      await _pump(tester, MemoryKeyValueStore());
      await _openSettings(tester, _en, 1280);

      // Language, theme, Persian digits and the saved inputs (Reset all
      // inputs), then the eleven rows of the shortcut list.
      expect(find.byType(SettingRow), findsNWidgets(4 + 11));
      expect(find.text(_en.settingsLanguage), findsOneWidget);
      expect(find.text(_en.settingsTheme), findsOneWidget);
      // Both language names in their own script, in English and in Persian.
      expect(find.text('English'), findsOneWidget);
      expect(find.text('فارسی'), findsOneWidget);
      expect(find.text(_en.themeDark), findsOneWidget);
      expect(find.text(_en.themeLight), findsOneWidget);
      // No Save button: the only text button is Reset all inputs.
      expect(find.byType(TraderTextButton), findsOneWidget);
      expect(find.text(_en.resetInputs), findsOneWidget);

      final c = tester.element(find.byType(SettingsScreen)).colors;
      Color? colorOf(String text) =>
          tester.widget<Text>(find.text(text)).style!.color;
      expect(colorOf('English'), c.accent);
      expect(colorOf('فارسی'), c.textDim);
      expect(colorOf(_en.themeDark), c.accent);
      expect(colorOf(_en.themeLight), c.textDim);
    });

    testWidgets('picking Persian applies at once and is saved', (tester) async {
      final store = _SpyStore();
      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);

      await tester.tap(find.text('فارسی'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_direction(tester), TextDirection.rtl);
      expect(find.text(_fa.settingsLanguage), findsOneWidget);
      expect(find.text(_fa.themeDark), findsOneWidget);
      expect(find.text(_en.settingsLanguage), findsNothing);
      // The rail followed the language too.
      expect(
        find.descendant(
          of: find.byType(NavRail),
          matching: find.text(_fa.navCalculators),
        ),
        findsOneWidget,
      );
      expect(store.data['language'], 'fa');
      expect(store.writes, ['language=fa']);
    });

    testWidgets('picking English again returns to LTR', (tester) async {
      final store = MemoryKeyValueStore({'language': 'fa'});
      await _pump(tester, store);
      await _openSettings(tester, _fa, 1280);
      expect(_direction(tester), TextDirection.rtl);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      expect(_direction(tester), TextDirection.ltr);
      expect(find.text(_en.settingsLanguage), findsOneWidget);
      expect(store.data['language'], 'en');
    });

    testWidgets('picking light applies at once and is saved', (tester) async {
      final store = _SpyStore();
      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);
      expect(_brightness(tester), Brightness.dark);
      expect(
        tester.element(find.byType(SettingsScreen)).colors.bg,
        TraderColors.dark.bg,
      );

      await tester.tap(find.text(_en.themeLight));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_brightness(tester), Brightness.light);
      expect(
        tester.element(find.byType(SettingsScreen)).colors.bg,
        TraderColors.light.bg,
      );
      expect(store.data['theme'], 'light');
      expect(store.writes, ['theme=light']);
    });

    testWidgets('the choices survive a restart', (tester) async {
      final store = MemoryKeyValueStore();
      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);
      await tester.tap(find.text('فارسی'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_fa.themeLight));
      await tester.pumpAndSettle();

      // Restart: a fresh ProviderScope over the same store.
      await _pump(tester, store);

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.locale, const Locale('fa'));
      expect(app.themeMode, ThemeMode.light);
      expect(find.text(_fa.calcTitle('quick')), findsWidgets);
      await _openSettings(tester, _fa, 1280);
      expect(_direction(tester), TextDirection.rtl);
      expect(_brightness(tester), Brightness.light);
    });
  });

  group('RTL layout', () {
    for (final locale in const [Locale('en'), Locale('fa')]) {
      final s = S(locale);
      final rtl = locale.languageCode == 'fa';
      final tag = locale.languageCode;

      for (final width in _widths) {
        testWidgets('$tag at $width: rows mirror and nothing overflows',
            (tester) async {
          await _pump(
            tester,
            MemoryKeyValueStore({'language': locale.languageCode}),
            width: width,
          );
          await _openSettings(tester, s, width);

          expect(tester.takeException(), isNull);
          expect(
            _direction(tester),
            rtl ? TextDirection.rtl : TextDirection.ltr,
          );

          final screen = tester.getRect(find.byType(SettingsScreen));
          for (final key in [
            SettingsScreen.languageRowKey,
            SettingsScreen.themeRowKey,
          ]) {
            final row = tester.getRect(find.byKey(key));
            // The row fits inside the screen: no sideways overflow.
            expect(row.left, greaterThanOrEqualTo(screen.left), reason: '$key');
            expect(row.right, lessThanOrEqualTo(screen.right), reason: '$key');
            // The row ends where the workspace ends: at most 1120 minus the
            // 24 px outer padding on each side.
            expect(row.width, lessThanOrEqualTo(1120 - 48), reason: '$key');
          }

          // Label at inline-start, control at inline-end.
          final label = tester.getCenter(find.text(s.settingsLanguage)).dx;
          final control = tester
              .getCenter(find.byType(
                SegmentedChoice<AppLanguage>,
              ))
              .dx;
          if (rtl) {
            expect(label, greaterThan(control));
          } else {
            expect(label, lessThan(control));
          }
          final themeLabel = tester.getCenter(find.text(s.settingsTheme)).dx;
          final themeControl = tester
              .getCenter(find.byType(
                SegmentedChoice<AppTheme>,
              ))
              .dx;
          if (rtl) {
            expect(themeLabel, greaterThan(themeControl));
          } else {
            expect(themeLabel, lessThan(themeControl));
          }

          // The control keeps its own width; the label column wraps instead.
          final controlBox =
              tester.getRect(find.byType(SegmentedChoice<AppLanguage>));
          expect(controlBox.left, greaterThanOrEqualTo(screen.left));
          expect(controlBox.right, lessThanOrEqualTo(screen.right));

          // Segment order mirrors: English first in LTR, on the left; in RTL
          // the first option sits on the right.
          final english = tester.getCenter(find.text('English')).dx;
          final persian = tester.getCenter(find.text('فارسی')).dx;
          if (rtl) {
            expect(english, greaterThan(persian));
          } else {
            expect(english, lessThan(persian));
          }
        });
      }

      testWidgets('$tag at 360: bottom navigation, screen fills the width',
          (tester) async {
        await _pump(
          tester,
          MemoryKeyValueStore({'language': locale.languageCode}),
          width: 360,
        );
        await _openSettings(tester, s, 360);

        expect(find.byType(BottomNav), findsOneWidget);
        final row = tester.getRect(find.byKey(SettingsScreen.languageRowKey));
        // 360 minus 24 px padding on both sides.
        expect(row.width, closeTo(360 - 48, 0.01));
      });
    }

    testWidgets('a long Persian description wraps without overflow at 360',
        (tester) async {
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      const locale = Locale('fa');
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('fa')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: buildTheme(Brightness.dark, locale),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: SettingRow(
                label: 'برچسب بسیار طولانی برای بررسی شکستن خط در تنظیمات',
                description:
                    'توضیح بسیار طولانی که باید در چند خط بشکند و ردیف را '
                    'از کادر بیرون نبرد',
                control: SegmentedChoice<int>(
                  options: const [
                    SegmentOption(value: 0, label: 'English'),
                    SegmentOption(value: 1, label: 'فارسی'),
                  ],
                  value: 0,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final row = tester.getRect(find.byType(SettingRow));
      expect(row.width, closeTo(360 - 48, 0.01));
      expect(row.height, greaterThan(Metrics.rowPointer));
    });
  });
  group('persian digits', () {
    test('off by default, and reading writes nothing', () {
      expect(const AppSettings().persianDigits, isFalse);
      expect(AppSettings.load(MemoryKeyValueStore()).persianDigits, isFalse);
      final store = _SpyStore();
      final c = _container(store);
      expect(c.read(persianDigitsProvider), isFalse);
      expect(store.writes, isEmpty);
    });

    test('a change is applied at once and written under its own key', () {
      final store = _SpyStore();
      final c = _container(store);
      final settings = c.read(settingsProvider.notifier);

      settings.setPersianDigits(true);
      expect(c.read(persianDigitsProvider), isTrue);
      expect(store.writes, ['persian_digits=true']);

      settings.setPersianDigits(true);
      expect(store.writes, ['persian_digits=true']);

      settings.setPersianDigits(false);
      expect(c.read(persianDigitsProvider), isFalse);
      expect(store.writes, ['persian_digits=true', 'persian_digits=false']);
    });

    test('it is independent of language and theme', () {
      final c = _container(MemoryKeyValueStore());
      final settings = c.read(settingsProvider.notifier);
      settings.setPersianDigits(true);
      expect(c.read(settingsProvider).language, AppLanguage.en);
      settings.setLanguage(AppLanguage.fa);
      settings.setLanguage(AppLanguage.en);
      expect(c.read(persianDigitsProvider), isTrue);
      expect(
        c.read(settingsProvider),
        const AppSettings(persianDigits: true),
      );
      expect(
        const AppSettings(persianDigits: true).hashCode,
        const AppSettings(persianDigits: true).hashCode,
      );
      expect(
        const AppSettings(persianDigits: true),
        isNot(const AppSettings()),
      );
    });

    test('a new session over the same store restores it', () {
      final store = MemoryKeyValueStore();
      _container(store).read(settingsProvider.notifier).setPersianDigits(true);
      expect(_container(store).read(persianDigitsProvider), isTrue);
    });

    test('anything but true is off', () {
      for (final stored in ['', 'false', 'True', 'TRUE', '1', 'yes', 'on']) {
        expect(
          AppSettings.load(MemoryKeyValueStore({'persian_digits': stored}))
              .persianDigits,
          isFalse,
          reason: stored,
        );
      }
      expect(
        AppSettings.load(MemoryKeyValueStore({'persian_digits': 'true'}))
            .persianDigits,
        isTrue,
      );
    });

    for (final s in [_en, _fa]) {
      testWidgets(
          'the row switches it, applied at once and saved '
          '(${s.locale.languageCode})', (tester) async {
        final store = _SpyStore();
        if (s.isFa) store.data['language'] = 'fa';
        await _pump(tester, store);
        await _openSettings(tester, s, 1280);

        expect(find.byKey(SettingsScreen.digitsRowKey), findsOneWidget);
        expect(find.text(s.settingsDigits), findsOneWidget);
        expect(find.text(s.settingsDigitsHint), findsOneWidget);
        expect(find.text(s.digitsOff), findsOneWidget);
        expect(find.text(s.digitsOn), findsOneWidget);
        final c = tester.element(find.byType(SettingsScreen)).colors;
        Color? colorOf(String text) =>
            tester.widget<Text>(find.text(text)).style!.color;
        expect(colorOf(s.digitsOff), c.accent);
        expect(colorOf(s.digitsOn), c.textDim);
        expect(
          DigitStyle.persianOf(tester.element(find.byType(SettingsScreen))),
          isFalse,
        );

        await tester.tap(find.text(s.digitsOn));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(colorOf(s.digitsOn), c.accent);
        expect(colorOf(s.digitsOff), c.textDim);
        expect(
          DigitStyle.persianOf(tester.element(find.byType(SettingsScreen))),
          isTrue,
        );
        expect(store.data['persian_digits'], 'true');
        expect(store.writes.where((w) => w.startsWith('persian')), [
          'persian_digits=true',
        ]);
      });
    }

    testWidgets('the row fits at 360 px in Persian', (tester) async {
      await _pump(tester, MemoryKeyValueStore({'language': 'fa'}), width: 360);
      await _openSettings(tester, _fa, 360);
      expect(tester.takeException(), isNull);
      expect(find.byKey(SettingsScreen.digitsRowKey), findsOneWidget);
    });
  });
}
