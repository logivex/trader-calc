import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';
import 'package:trader_calc_app/features/settings/settings_screen.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/widgets/widgets.dart';
import 'package:trader_core/trader_core.dart';

const _en = S(Locale('en'));
const _fa = S(Locale('fa'));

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

Settings _defaultsOf(ProviderContainer c) => c.read(calcDefaultsProvider);

/// Riverpod refreshes a provider that depends on another one (and tells its
/// listeners) one microtask after the change, so tests wait for it.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

List<double> _values(Settings s) => [s.fee, s.lev, s.risk, s.mmr];

Future<void> _pump(
  WidgetTester tester,
  KeyValueStore store, {
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 1400);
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

Future<void> _openSettings(WidgetTester tester, S s, double width) async {
  final label = width < 840 ? s.navShortSettings : s.navSettings;
  await tester.tap(find.widgetWithText(NavTarget, label));
  await tester.pumpAndSettle();
}

Finder _field(CalcDefault key) => find.descendant(
      of: find.byKey(SettingsScreen.defaultFieldKey(key)),
      matching: find.byType(TextField),
    );

String _text(WidgetTester tester, CalcDefault key) =>
    tester.widget<TextField>(_field(key)).controller!.text;

ProviderContainer _scope(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));

void main() {
  group('acceptDefault: the Python changed() rules', () {
    const unparsable = [
      'abc',
      '1..2',
      '1e',
      '--1',
      'nan',
      'inf',
      '1 2 x',
      '\$'
    ];
    const blank = ['', ' ', '   ', '\t', '\u00A0'];
    const tooBig = ['1e999', '-1e999'];

    for (final key in CalcDefault.values) {
      group(key.name, () {
        for (final text in unparsable) {
          test('unparsable "$text" is ignored', () {
            expect(acceptDefault(key, text), isNull);
          });
        }
        for (final text in blank) {
          test('blank "${text.codeUnits}" is ignored', () {
            expect(acceptDefault(key, text), isNull);
          });
        }
        for (final text in tooBig) {
          test('non-finite "$text" is ignored', () {
            expect(acceptDefault(key, text), isNull);
          });
        }
        for (final text in [
          '-0.1',
          '-1',
          '-100',
          '\u22121',
          '\u20132',
          '-5%'
        ]) {
          test('negative "$text" is ignored', () {
            expect(acceptDefault(key, text), isNull);
          });
        }
        test('the shortcuts of core parseNumber still work', () {
          // Sign, spaces, a percent sign, Persian digits and a trailing dot.
          expect(acceptDefault(key, '+7'), 7);
          expect(acceptDefault(key, '2.5'), 2.5);
          expect(acceptDefault(key, ' 2.5 '), 2.5);
          expect(acceptDefault(key, '3%'), 3);
          expect(acceptDefault(key, '\u06F2\u066B\u06F5'), 2.5);
          expect(acceptDefault(key, '1.'), 1);
        });
      });
    }

    group('zero', () {
      for (final key in [CalcDefault.fee, CalcDefault.risk, CalcDefault.mmr]) {
        test('${key.name} accepts 0 (only negatives are refused)', () {
          expect(acceptDefault(key, '0'), 0);
          expect(acceptDefault(key, '0.0'), 0);
        });
      }
    });

    group('lev < 1', () {
      test('is ignored', () {
        expect(acceptDefault(CalcDefault.lev, '0'), isNull);
        expect(acceptDefault(CalcDefault.lev, '0.5'), isNull);
        expect(acceptDefault(CalcDefault.lev, '0.9999999'), isNull);
        expect(acceptDefault(CalcDefault.lev, '1e-3'), isNull);
      });
      test('1 and above are accepted', () {
        expect(acceptDefault(CalcDefault.lev, '1'), 1);
        expect(acceptDefault(CalcDefault.lev, '1.0001'), 1.0001);
        expect(acceptDefault(CalcDefault.lev, '125'), 125);
        expect(acceptDefault(CalcDefault.lev, '1k'), 1000);
      });
      test('the rule belongs to leverage only', () {
        for (final key in [
          CalcDefault.fee,
          CalcDefault.risk,
          CalcDefault.mmr,
        ]) {
          expect(acceptDefault(key, '0.5'), 0.5, reason: key.name);
        }
      });
    });

    group('mmr >= 50', () {
      test('is ignored', () {
        expect(acceptDefault(CalcDefault.mmr, '50'), isNull);
        expect(acceptDefault(CalcDefault.mmr, '50.0'), isNull);
        expect(acceptDefault(CalcDefault.mmr, '50.0001'), isNull);
        expect(acceptDefault(CalcDefault.mmr, '100'), isNull);
        expect(acceptDefault(CalcDefault.mmr, '1k'), isNull);
      });
      test('below 50 is accepted', () {
        expect(acceptDefault(CalcDefault.mmr, '49.9999'), 49.9999);
        expect(acceptDefault(CalcDefault.mmr, '49'), 49);
        expect(acceptDefault(CalcDefault.mmr, '0.5'), 0.5);
      });
      test('the rule belongs to maintenance margin only', () {
        for (final key in [
          CalcDefault.fee,
          CalcDefault.lev,
          CalcDefault.risk,
        ]) {
          expect(acceptDefault(key, '50'), 50, reason: key.name);
          expect(acceptDefault(key, '100'), 100, reason: key.name);
        }
      });
    });
  });

  group('the provider', () {
    test('starts with the core defaults', () {
      final c = _container(MemoryKeyValueStore());
      final s = _defaultsOf(c);
      expect(s, isA<Settings>());
      expect(_values(s), [0.05, 10.0, 1.0, 0.5]);
      expect(_values(s), _values(const Settings()));
    });

    test('reading it writes nothing', () {
      final store = _SpyStore();
      final c = _container(store);
      _defaultsOf(c);
      expect(store.writes, isEmpty);
    });

    test('a valid change updates the provider at once and saves it', () {
      final store = _SpyStore();
      final c = _container(store);
      final settings = c.read(settingsProvider.notifier);

      settings.setDefault(CalcDefault.fee, '0.1');
      settings.setDefault(CalcDefault.lev, '25');
      settings.setDefault(CalcDefault.risk, '2');
      settings.setDefault(CalcDefault.mmr, '0.4');

      expect(_values(_defaultsOf(c)), [0.1, 25.0, 2.0, 0.4]);
      expect(store.data, {
        'default_fee': '0.1',
        'default_lev': '25.0',
        'default_risk': '2.0',
        'default_mmr': '0.4',
      });
    });

    test('one default does not touch the others', () {
      final c = _container(MemoryKeyValueStore());
      c.read(settingsProvider.notifier).setDefault(CalcDefault.risk, '3');
      expect(_values(_defaultsOf(c)), [0.05, 10.0, 3.0, 0.5]);
    });

    test('typing key by key ends on the last valid value', () {
      final c = _container(MemoryKeyValueStore());
      final settings = c.read(settingsProvider.notifier);
      // "" is ignored, "1" and "1." parse, "1.5" is the result; then the
      // user deletes everything: the last valid value stays.
      for (final text in ['', '1', '1.', '1.5', '1.', '1', '']) {
        settings.setDefault(CalcDefault.fee, text);
      }
      expect(_defaultsOf(c).fee, 1.0);
    });

    test('language and theme changes keep the defaults object', () async {
      final c = _container(MemoryKeyValueStore());
      c.read(settingsProvider.notifier).setDefault(CalcDefault.fee, '0.2');
      final before = _defaultsOf(c);
      var notified = 0;
      c.listen(calcDefaultsProvider, (_, __) => notified++);

      c.read(settingsProvider.notifier)
        ..setLanguage(AppLanguage.fa)
        ..setTheme(AppTheme.light);
      await _settle();

      expect(identical(_defaultsOf(c), before), isTrue);
      expect(notified, 0);
    });

    test('a defaults change does not touch language and theme', () {
      final store = MemoryKeyValueStore({'language': 'fa', 'theme': 'light'});
      final c = _container(store);
      c.read(settingsProvider.notifier).setDefault(CalcDefault.lev, '5');
      final s = c.read(settingsProvider);
      expect(s.language, AppLanguage.fa);
      expect(s.theme, AppTheme.light);
      expect(store.data['language'], 'fa');
      expect(store.data['theme'], 'light');
    });

    test('listeners hear about a change, not about an ignored edit', () async {
      final c = _container(MemoryKeyValueStore());
      var notified = 0;
      c.listen(calcDefaultsProvider, (_, __) => notified++);
      final settings = c.read(settingsProvider.notifier);

      settings.setDefault(CalcDefault.fee, 'abc');
      settings.setDefault(CalcDefault.fee, '0.05'); // same value
      await _settle();
      expect(notified, 0);

      settings.setDefault(CalcDefault.fee, '0.06');
      await _settle();
      expect(notified, 1);
      expect(_defaultsOf(c).fee, 0.06);
    });
  });

  group('ignored edits change nothing and write nothing', () {
    // (key, text, why)
    const cases = <(CalcDefault, String, String)>[
      (CalcDefault.fee, 'abc', 'unparsable'),
      (CalcDefault.fee, '', 'blank'),
      (CalcDefault.fee, '   ', 'blank spaces'),
      (CalcDefault.fee, '-0.01', 'negative'),
      (CalcDefault.lev, '0.99', 'lev < 1'),
      (CalcDefault.lev, '0', 'lev 0'),
      (CalcDefault.lev, '-5', 'negative lev'),
      (CalcDefault.lev, 'x', 'unparsable lev'),
      (CalcDefault.risk, '-1', 'negative risk'),
      (CalcDefault.risk, '1e999', 'not finite'),
      (CalcDefault.mmr, '50', 'mmr = 50'),
      (CalcDefault.mmr, '75', 'mmr > 50'),
      (CalcDefault.mmr, '', 'blank mmr'),
      (CalcDefault.mmr, '-0.5', 'negative mmr'),
    ];
    for (final (key, text, why) in cases) {
      test('${key.name} "$text" ($why)', () {
        final store = _SpyStore();
        final c = _container(store);
        final before = _values(_defaultsOf(c));
        final settingsBefore = c.read(settingsProvider);

        c.read(settingsProvider.notifier).setDefault(key, text);

        expect(_values(_defaultsOf(c)), before);
        expect(c.read(settingsProvider), settingsBefore);
        expect(store.writes, isEmpty);
        expect(store.data, isEmpty);
      });
    }

    test('after an accepted value, a bad one leaves that value in place', () {
      final store = _SpyStore();
      final c = _container(store);
      final settings = c.read(settingsProvider.notifier);
      settings.setDefault(CalcDefault.lev, '20');
      settings.setDefault(CalcDefault.lev, '0.5');
      settings.setDefault(CalcDefault.lev, 'abc');
      settings.setDefault(CalcDefault.lev, '');

      expect(_defaultsOf(c).lev, 20);
      expect(store.writes, ['default_lev=20.0']);
    });

    test('an unchanged value writes nothing', () {
      final store = _SpyStore();
      final c = _container(store);
      final settings = c.read(settingsProvider.notifier);
      settings.setDefault(CalcDefault.fee, '0.05');
      settings.setDefault(CalcDefault.lev, '10');
      settings.setDefault(CalcDefault.risk, '1.0');
      settings.setDefault(CalcDefault.mmr, '0.50');
      expect(store.writes, isEmpty);
    });
  });

  group('persistence', () {
    test('a new session over the same store restores the defaults', () {
      final store = MemoryKeyValueStore();
      final first = _container(store);
      first.read(settingsProvider.notifier)
        ..setDefault(CalcDefault.fee, '0.07')
        ..setDefault(CalcDefault.lev, '50')
        ..setDefault(CalcDefault.risk, '0.5')
        ..setDefault(CalcDefault.mmr, '1.5');

      final second = _container(store);
      expect(_values(_defaultsOf(second)), [0.07, 50.0, 0.5, 1.5]);
    });

    test('values survive the text round trip exactly', () {
      const awkward = [
        0.05,
        0.1 + 0.2,
        1e-7,
        123456789.123456789,
        1e21,
        5e-324,
        0.0,
      ];
      for (final x in awkward) {
        final store = MemoryKeyValueStore();
        _container(store)
            .read(settingsProvider.notifier)
            .setDefault(CalcDefault.risk, x.toString());
        final loaded = _defaultsOf(_container(store)).risk;
        expect(loaded, x, reason: '$x');
      }
    });

    test('a stored value can be typed in any form core parseNumber reads', () {
      final c = _container(MemoryKeyValueStore());
      final settings = c.read(settingsProvider.notifier);
      settings.setDefault(CalcDefault.risk, '2.5k');
      expect(_defaultsOf(c).risk, 2500);
      expect(_defaultsOf(_container(c.read(keyValueStoreProvider))).risk, 2500);
    });

    test('language, theme and defaults live side by side in one store', () {
      final store = MemoryKeyValueStore();
      final c = _container(store);
      c.read(settingsProvider.notifier)
        ..setLanguage(AppLanguage.fa)
        ..setTheme(AppTheme.light)
        ..setDefault(CalcDefault.mmr, '2');
      expect(store.data, {
        'language': 'fa',
        'theme': 'light',
        'default_mmr': '2.0',
      });
      final again = _container(store).read(settingsProvider);
      expect(again.language, AppLanguage.fa);
      expect(again.theme, AppTheme.light);
      expect(again.defaults.mmr, 2);
    });

    test('an empty store gives the core defaults', () {
      final s = AppSettings.load(MemoryKeyValueStore());
      expect(_values(s.defaults), _values(const Settings()));
      expect(s, const AppSettings());
    });

    // (key, stored text)
    const corrupt = <(CalcDefault, String)>[
      (CalcDefault.fee, ''),
      (CalcDefault.fee, 'abc'),
      (CalcDefault.fee, '-0.05'),
      (CalcDefault.fee, 'NaN'),
      (CalcDefault.fee, 'Infinity'),
      (CalcDefault.lev, '0.5'),
      (CalcDefault.lev, '0'),
      (CalcDefault.lev, '-10'),
      (CalcDefault.risk, '-1'),
      (CalcDefault.risk, ' '),
      (CalcDefault.mmr, '50'),
      (CalcDefault.mmr, '60'),
      (CalcDefault.mmr, '-0.5'),
    ];
    for (final (key, bad) in corrupt) {
      test('stored ${key.name} "$bad" falls back to the default', () {
        final store = MemoryKeyValueStore({key.storageKey: bad});
        final loaded = AppSettings.load(store).defaults;
        expect(key.read(loaded), key.read(const Settings()));
      });
    }

    test('a bad value does not spoil the good ones next to it', () {
      final store = MemoryKeyValueStore({
        'default_fee': '0.1',
        'default_lev': '0.2', // lev < 1
        'default_risk': '4',
        'default_mmr': '99', // mmr >= 50
      });
      expect(_values(AppSettings.load(store).defaults), [0.1, 10.0, 4.0, 0.5]);
    });

    test('equality and hashCode include the defaults', () {
      final a = AppSettings.load(MemoryKeyValueStore({'default_fee': '0.2'}));
      final b = AppSettings.load(MemoryKeyValueStore({'default_fee': '0.2'}));
      final c = AppSettings.load(MemoryKeyValueStore({'default_fee': '0.3'}));
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(a, isNot(const AppSettings()));
    });

    test('platform store (shared_preferences) keeps the defaults', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final first = await SharedPreferencesStore.open();
      final c = _container(first);
      c.read(settingsProvider.notifier)
        ..setDefault(CalcDefault.fee, '0.02')
        ..setDefault(CalcDefault.lev, '3');
      // Writes are async; let them finish before the next "start".
      await Future<void>.delayed(Duration.zero);

      final second = await SharedPreferencesStore.open();
      expect(_values(AppSettings.load(second).defaults), [0.02, 3.0, 1.0, 0.5]);
    });

    test('a value of the wrong kind reads as the default', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({
        'default_fee': 5,
        'default_lev': true,
      });
      final store = await SharedPreferencesStore.open();
      expect(
          _values(AppSettings.load(store).defaults), _values(const Settings()));
    });
  });

  group('strings', () {
    final persian = RegExp(r'[\u0600-\u06FF]');
    test('every new string has English and Persian text', () {
      final pairs = <(String, String)>[
        (_en.settingsSubtitle, _fa.settingsSubtitle),
        (_en.settingsDefaults, _fa.settingsDefaults),
        (_en.settingsDefaultsHint, _fa.settingsDefaultsHint),
        (_en.settingsDefaultInvalid, _fa.settingsDefaultInvalid),
        (_en.defaultFee, _fa.defaultFee),
        (_en.defaultLev, _fa.defaultLev),
        (_en.defaultRisk, _fa.defaultRisk),
        (_en.defaultMmr, _fa.defaultMmr),
      ];
      for (final (en, fa) in pairs) {
        expect(en.trim(), isNotEmpty);
        expect(fa.trim(), isNotEmpty);
        expect(fa, isNot(en), reason: en);
        expect(persian.hasMatch(en), isFalse, reason: en);
        expect(persian.hasMatch(fa), isTrue, reason: fa);
      }
    });
  });

  group('settings screen', () {
    testWidgets('shows the four defaults pre-filled (en)', (tester) async {
      await _pump(tester, MemoryKeyValueStore());
      await _openSettings(tester, _en, 1280);

      expect(find.byType(NumberField), findsNWidgets(4));
      expect(find.text(_en.settingsDefaults), findsOneWidget);
      expect(find.text(_en.defaultFee), findsOneWidget);
      expect(find.text(_en.defaultLev), findsOneWidget);
      expect(find.text(_en.defaultRisk), findsOneWidget);
      expect(find.text(_en.defaultMmr), findsOneWidget);
      expect(find.text(_en.settingsDefaultsHint), findsOneWidget);
      // Python dflt(): the saved value with :g formatting.
      expect(_text(tester, CalcDefault.fee), '0.05');
      expect(_text(tester, CalcDefault.lev), '10');
      expect(_text(tester, CalcDefault.risk), '1');
      expect(_text(tester, CalcDefault.mmr), '0.5');
      // Still no Save button: the only text button is Reset all inputs.
      expect(find.byType(TraderTextButton), findsOneWidget);
      expect(find.text(_en.resetInputs), findsOneWidget);
    });

    testWidgets('shows the four defaults in Persian', (tester) async {
      await _pump(tester, MemoryKeyValueStore({'language': 'fa'}));
      await _openSettings(tester, _fa, 1280);

      expect(find.text(_fa.settingsDefaults), findsOneWidget);
      expect(find.text(_fa.defaultFee), findsOneWidget);
      expect(find.text(_fa.defaultLev), findsOneWidget);
      expect(find.text(_fa.defaultRisk), findsOneWidget);
      expect(find.text(_fa.defaultMmr), findsOneWidget);
      expect(find.text(_en.defaultFee), findsNothing);
      // Numbers stay Western digits and LTR.
      expect(_text(tester, CalcDefault.fee), '0.05');
    });

    testWidgets('fields show the saved values, not the core defaults',
        (tester) async {
      await _pump(
        tester,
        MemoryKeyValueStore({
          'default_fee': '0.1',
          'default_lev': '25.0',
          'default_risk': '0.75',
          'default_mmr': '1e-07',
        }),
      );
      await _openSettings(tester, _en, 1280);

      expect(_text(tester, CalcDefault.fee), '0.1');
      expect(_text(tester, CalcDefault.lev), '25');
      expect(_text(tester, CalcDefault.risk), '0.75');
      expect(_text(tester, CalcDefault.mmr), '1e-07');
    });

    testWidgets('typing a valid value applies at once and is saved',
        (tester) async {
      final store = _SpyStore();
      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);

      await tester.enterText(_field(CalcDefault.fee), '0.08');
      await tester.enterText(_field(CalcDefault.lev), '20');
      await tester.pump();

      expect(_defaultsOf(_scope(tester)).fee, 0.08);
      expect(_defaultsOf(_scope(tester)).lev, 20);
      expect(store.data['default_fee'], '0.08');
      expect(store.data['default_lev'], '20.0');
      // The text stays as typed.
      expect(_text(tester, CalcDefault.fee), '0.08');
    });

    testWidgets('typing an ignored value keeps the last valid one',
        (tester) async {
      final store = _SpyStore();
      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);

      await tester.enterText(_field(CalcDefault.lev), '0.5'); // lev < 1
      await tester.enterText(_field(CalcDefault.mmr), '50'); // mmr >= 50
      await tester.enterText(_field(CalcDefault.risk), '-2'); // negative
      await tester.enterText(_field(CalcDefault.fee), ''); // blank
      await tester.pump();

      expect(_values(_defaultsOf(_scope(tester))), [0.05, 10.0, 1.0, 0.5]);
      expect(store.writes, isEmpty);
      // Like the Python entry, the field keeps what was typed.
      expect(_text(tester, CalcDefault.lev), '0.5');
      expect(_text(tester, CalcDefault.mmr), '50');
      expect(_text(tester, CalcDefault.risk), '-2');
      expect(_text(tester, CalcDefault.fee), '');
    });

    testWidgets('unparsable text shows the warn caption after blur',
        (tester) async {
      await _pump(tester, MemoryKeyValueStore());
      await _openSettings(tester, _en, 1280);

      await tester.enterText(_field(CalcDefault.fee), 'abc');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();

      expect(find.text(_en.settingsDefaultInvalid), findsOneWidget);
      expect(_defaultsOf(_scope(tester)).fee, 0.05);
    });

    testWidgets('a bad edit after a good one keeps the good value',
        (tester) async {
      final store = MemoryKeyValueStore();
      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);

      await tester.enterText(_field(CalcDefault.lev), '30');
      await tester.enterText(_field(CalcDefault.lev), '0');
      await tester.pump();

      expect(_defaultsOf(_scope(tester)).lev, 30);
      expect(store.data['default_lev'], '30.0');
    });

    testWidgets('the values survive a restart', (tester) async {
      final store = MemoryKeyValueStore();
      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);
      await tester.enterText(_field(CalcDefault.risk), '2.5');
      await tester.enterText(_field(CalcDefault.mmr), '0.4');
      await tester.pump();

      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);

      expect(_text(tester, CalcDefault.risk), '2.5');
      expect(_text(tester, CalcDefault.mmr), '0.4');
      expect(_defaultsOf(_scope(tester)).risk, 2.5);
    });

    testWidgets('switching language keeps the typed text and the values',
        (tester) async {
      final store = MemoryKeyValueStore();
      await _pump(tester, store);
      await _openSettings(tester, _en, 1280);
      await tester.enterText(_field(CalcDefault.fee), '0.9');
      await tester.enterText(_field(CalcDefault.lev), '0'); // ignored
      await tester.pump();

      await tester.tap(find.text('فارسی'));
      await tester.pumpAndSettle();

      expect(find.text(_fa.defaultFee), findsOneWidget);
      expect(_text(tester, CalcDefault.fee), '0.9');
      expect(_text(tester, CalcDefault.lev), '0');
      expect(_defaultsOf(_scope(tester)).fee, 0.9);
      expect(_defaultsOf(_scope(tester)).lev, 10);
    });

    for (final locale in const [Locale('en'), Locale('fa')]) {
      final s = S(locale);
      final rtl = locale.languageCode == 'fa';
      for (final width in const [360.0, 1280.0]) {
        testWidgets('${locale.languageCode} at $width: fields fit and mirror',
            (tester) async {
          await _pump(
            tester,
            MemoryKeyValueStore({'language': locale.languageCode}),
            width: width,
          );
          await _openSettings(tester, s, width);

          expect(tester.takeException(), isNull);
          final screen = tester.getRect(find.byType(SettingsScreen));
          for (final key in CalcDefault.values) {
            final row = tester.getRect(
              find.byKey(SettingsScreen.defaultFieldKey(key)),
            );
            expect(row.left, greaterThanOrEqualTo(screen.left),
                reason: key.name);
            expect(row.right, lessThanOrEqualTo(screen.right),
                reason: key.name);
            expect(row.width, lessThanOrEqualTo(1120 - 48), reason: key.name);
          }

          // Label at inline-start, value at inline-end.
          final label = tester.getCenter(find.text(s.defaultFee)).dx;
          final value = tester.getCenter(_field(CalcDefault.fee)).dx;
          if (rtl) {
            expect(label, greaterThan(value));
          } else {
            expect(label, lessThan(value));
          }
          // The number itself is left-to-right in both languages.
          final field = tester.widget<TextField>(_field(CalcDefault.fee));
          expect(field.textDirection, TextDirection.ltr);
        });
      }
    }
  });
}
