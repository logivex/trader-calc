import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calc_inputs_storage.dart';
import 'package:trader_calc_app/features/calculators/calc_providers.dart';
import 'package:trader_calc_app/features/calculators/calc_spec.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';
import 'package:trader_calc_app/features/settings/settings_screen.dart';
import 'package:trader_calc_app/l10n/calc_texts.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/widgets/widgets.dart';
import 'package:trader_core/trader_core.dart';

const _en = S(Locale('en'));
const _fa = S(Locale('fa'));
const _locales = [Locale('en'), Locale('fa')];
final _persianLetters = RegExp(r'[\u0600-\u06FF]');

/// A fake store that records every write, in order.
class _SpyStore extends MemoryKeyValueStore {
  _SpyStore([super.initial]);

  final List<String> writes = [];

  @override
  Future<void> writeString(String key, String value) {
    writes.add(key);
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

/// Lets the providers deliver what changed (a changed default reaches the
/// listener of the calculators one microtask later).
Future<void> _flush() => Future<void>.delayed(Duration.zero);

/// Every number input gets a text of its own and every choice its last
/// option, so a round trip shows any key that gets lost.
Map<String, String> _edited(CalcSpec spec) {
  var n = 0;
  return {
    for (final f in spec.inputs)
      f.key: f is ChoiceInput ? f.options.last.value : '${++n}.5',
  };
}

/// The saved JSON of calculator [id] as a map of text by input key.
Map<String, String> _saved(KeyValueStore store, String id) =>
    Map<String, String>.from(
      jsonDecode(store.readString(calcInputsKey(id))!) as Map,
    );

Settings _defaultsOf(ProviderContainer c) => c.read(calcDefaultsProvider);

void main() {
  group('saved inputs: the pure functions', () {
    test('every calculator has its own key', () {
      final keys = {for (final id in calcSpecs.keys) calcInputsKey(id)};
      expect(keys.length, calcSpecs.length);
    });

    test('a snapshot lists every input in screen order', () {
      for (final spec in calcSpecs.values) {
        final json = jsonDecode(encodeCalcInputs(spec, _edited(spec))) as Map;
        expect(
          json.keys.toList(),
          [for (final f in spec.inputs) f.key],
          reason: spec.id,
        );
      }
    });

    test('what is saved comes back for all 13 calculators', () {
      expect(calcSpecs.length, 13);
      for (final spec in calcSpecs.values) {
        final edited = _edited(spec);
        final back = restoreCalcInputs(
          spec,
          encodeCalcInputs(spec, edited),
          const Settings(),
        );
        expect(back, edited, reason: spec.id);
      }
    });

    test('nothing saved, or something unreadable, gives the defaults', () {
      const unreadable = <String?>[
        null,
        '',
        'not json',
        '{',
        '[]',
        '"text"',
        '42',
        'null',
        '{"margin": 5, "fee": null, "lev": ["1"], "entry": {"a": "1"}}',
      ];
      final defaults = pnlSpec.initialTexts(const Settings());
      for (final raw in unreadable) {
        expect(
          restoreCalcInputs(pnlSpec, raw, const Settings()),
          defaults,
          reason: '$raw',
        );
      }
    });

    test('a saved text wins over the default, a blank one too', () {
      final texts = restoreCalcInputs(
        pnlSpec,
        jsonEncode({
          'side': 'Short',
          'margin': 'abc',
          'lev': '2k',
          'fee': '',
        }),
        const Settings(),
      );
      expect(texts['side'], 'Short');
      // Python restore does not check numbers: the screen shows its caption.
      expect(texts['margin'], 'abc');
      expect(texts['lev'], '2k');
      // Blank is the user's choice, not a reason to go back to 0.05.
      expect(texts['fee'], '');
      expect(texts['entry'], '');
    });

    test('a choice that is not an option keeps the default', () {
      final texts = restoreCalcInputs(
        pnlSpec,
        jsonEncode({'side': 'Up', 'margin': '5'}),
        const Settings(),
      );
      expect(texts['side'], 'Long');
      expect(texts['margin'], '5');
    });

    test('unknown keys are ignored and missing ones start from the defaults',
        () {
      final texts = restoreCalcInputs(
        pnlSpec,
        jsonEncode({'nope': 'x', 'margin': '7'}),
        const Settings(fee: 0.2),
      );
      expect(texts.containsKey('nope'), isFalse);
      expect(texts['margin'], '7');
      // Not saved: the current default of Settings, as on a new page.
      expect(texts['fee'], '0.2');
      expect(texts['lev'], '1');
    });
  });

  group('retargetCalcInputs (Python Page.retarget)', () {
    const old = Settings();

    test('an input that holds the old default follows the new one', () {
      final texts = pnlSpec.initialTexts(old);
      final next = old.copyWith(fee: 0.1);
      expect(
        retargetCalcInputs(pnlSpec, texts, old, next),
        {...texts, 'fee': '0.1'},
      );
    });

    test('a text the user typed is left alone, also a blank one', () {
      final next = old.copyWith(fee: 0.1);
      for (final typed in ['0.3', '', '0.050', 'abc']) {
        final texts = {...pnlSpec.initialTexts(old), 'fee': typed};
        expect(
          retargetCalcInputs(pnlSpec, texts, old, next),
          isNull,
          reason: 'fee "$typed"',
        );
      }
    });

    test('only the inputs of the changed default move', () {
      final texts = {
        ...sizeSpec.initialTexts(old),
        'risk': '2', // typed
      };
      final next = old.copyWith(fee: 0.1, lev: 20, risk: 3);
      final updated = retargetCalcInputs(sizeSpec, texts, old, next)!;
      expect(updated['risk'], '2');
      expect(updated['lev'], '20');
      expect(updated['fee'], '0.1');
      expect(updated['bal'], '');
      expect(updated['side'], 'Long');
    });

    test('maintenance margin and leverage on the liquidation screen', () {
      final texts = liqSpec.initialTexts(old);
      final next = old.copyWith(lev: 25, mmr: 1);
      final updated = retargetCalcInputs(liqSpec, texts, old, next)!;
      expect(updated['lev'], '25');
      expect(updated['mmr'], '1');
    });

    test('nothing to do: no change of default, or no input follows it', () {
      final texts = pnlSpec.initialTexts(old);
      expect(retargetCalcInputs(pnlSpec, texts, old, old), isNull);
      // mmr is not used by Trade P&L.
      expect(
        retargetCalcInputs(pnlSpec, texts, old, old.copyWith(mmr: 2)),
        isNull,
      );
      // Quick % has no input that follows a default.
      expect(
        retargetCalcInputs(
          quickSpec,
          quickSpec.initialTexts(old),
          old,
          old.copyWith(fee: 0.1, lev: 5, risk: 2, mmr: 1),
        ),
        isNull,
      );
    });

    test('several defaults can change at once', () {
      // size follows fee, lev and risk: all three move together.
      final texts = sizeSpec.initialTexts(old);
      final next = old.copyWith(fee: 0.2, lev: 5, risk: 0.5);
      final updated = retargetCalcInputs(sizeSpec, texts, old, next)!;
      expect(updated['fee'], '0.2');
      expect(updated['lev'], '5');
      expect(updated['risk'], '0.5');
    });
  });

  group('saved inputs per calculator (providers)', () {
    test('opening a calculator shows the defaults and writes nothing', () {
      final store = _SpyStore();
      final c = _container(store);

      expect(
        c.read(calcInputsProvider('pnl')),
        pnlSpec.initialTexts(const Settings()),
      );
      expect(store.writes, isEmpty);
    });

    test('a change is saved under the key of its own calculator', () {
      final store = _SpyStore();
      final c = _container(store);

      c.read(calcInputsProvider('pnl').notifier).set('margin', '1000');

      expect(store.writes, [calcInputsKey('pnl')]);
      expect(_saved(store, 'pnl'), {
        ...pnlSpec.initialTexts(const Settings()),
        'margin': '1000',
      });
    });

    test('the same text again writes nothing', () {
      final store = _SpyStore();
      final c = _container(store);
      final inputs = c.read(calcInputsProvider('pnl').notifier);

      inputs.set('margin', '1000');
      inputs.set('margin', '1000');

      expect(store.writes.length, 1);
    });

    test('calculators do not share their inputs', () {
      final store = _SpyStore();
      final c = _container(store);

      c.read(calcInputsProvider('quick').notifier).set('inv', '500');
      c.read(calcInputsProvider('size').notifier).set('bal', '9000');

      expect(c.read(calcInputsProvider('quick'))['inv'], '500');
      expect(c.read(calcInputsProvider('size'))['bal'], '9000');
      expect(c.read(calcInputsProvider('pnl'))['margin'], '');
      expect(
        store.data.keys.toSet(),
        {calcInputsKey('quick'), calcInputsKey('size')},
      );
    });

    test('a new start shows what was saved', () {
      final store = MemoryKeyValueStore();
      final first = _container(store);
      final inputs = first.read(calcInputsProvider('pnl').notifier);
      inputs.set('side', 'Short');
      inputs.set('margin', '1000');
      inputs.set('fee', '');

      final second = _container(store);
      final texts = second.read(calcInputsProvider('pnl'));
      expect(texts['side'], 'Short');
      expect(texts['margin'], '1000');
      expect(texts['fee'], '');
      expect(texts['lev'], '1');
    });

    test('a damaged saved value gives the defaults, not an error', () {
      final store = MemoryKeyValueStore({
        calcInputsKey('pnl'): 'garbage',
        calcInputsKey('quick'): '{"inv": 7}',
      });
      final c = _container(store);

      expect(
        c.read(calcInputsProvider('pnl')),
        pnlSpec.initialTexts(const Settings()),
      );
      expect(
        c.read(calcInputsProvider('quick')),
        quickSpec.initialTexts(const Settings()),
      );
    });

    test('Clear restores the defaults and saves them', () {
      final store = _SpyStore();
      final c = _container(store);
      final inputs = c.read(calcInputsProvider('pnl').notifier);
      inputs.set('side', 'Short');
      inputs.set('margin', '1000');
      inputs.set('fee', '0.3');

      inputs.clear();

      final defaults = pnlSpec.initialTexts(const Settings());
      expect(c.read(calcInputsProvider('pnl')), defaults);
      expect(_saved(store, 'pnl'), defaults);
      expect(_container(store).read(calcInputsProvider('pnl')), defaults);
    });

    test('Clear starts from the current default of Settings', () async {
      final store = _SpyStore();
      final c = _container(store);
      final inputs = c.read(calcInputsProvider('pnl').notifier);
      c.read(settingsProvider.notifier).setDefault(CalcDefault.fee, '0.2');
      await _flush();
      inputs.set('fee', '0.3');

      inputs.clear();

      expect(c.read(calcInputsProvider('pnl'))['fee'], '0.2');
      expect(_saved(store, 'pnl')['fee'], '0.2');
    });
  });

  group('a changed default (Python App.defaults_changed)', () {
    test('updates the open calculators and saves them', () async {
      final store = _SpyStore();
      final c = _container(store);
      c.read(calcInputsRetargetProvider);
      final pnl = c.read(calcInputsProvider('pnl').notifier);
      pnl.set('margin', '1000');

      c.read(settingsProvider.notifier).setDefault(CalcDefault.fee, '0.1');
      await _flush();

      expect(c.read(calcInputsProvider('pnl'))['fee'], '0.1');
      expect(c.read(calcInputsProvider('pnl'))['margin'], '1000');
      expect(_saved(store, 'pnl')['fee'], '0.1');
    });

    test('leaves a typed value alone', () async {
      final store = _SpyStore();
      final c = _container(store);
      c.read(calcInputsRetargetProvider);
      final pnl = c.read(calcInputsProvider('pnl').notifier);
      pnl.set('fee', '0.3');

      c.read(settingsProvider.notifier).setDefault(CalcDefault.fee, '0.1');
      await _flush();

      expect(c.read(calcInputsProvider('pnl'))['fee'], '0.3');
    });

    test('also reaches the saved inputs of calculators not opened yet',
        () async {
      const old = Settings();
      final store = _SpyStore({
        calcInputsKey('pnl'): encodeCalcInputs(
          pnlSpec,
          {...pnlSpec.initialTexts(old), 'margin': '500'},
        ),
        calcInputsKey('size'): encodeCalcInputs(
          sizeSpec,
          {...sizeSpec.initialTexts(old), 'risk': '2'},
        ),
        calcInputsKey('liq'): encodeCalcInputs(
          liqSpec,
          {...liqSpec.initialTexts(old), 'mmr': '0.7'},
        ),
      });
      final c = _container(store);
      // What the app root does: it listens from the start.
      c.read(calcInputsRetargetProvider);

      c.read(settingsProvider.notifier)
        ..setDefault(CalcDefault.fee, '0.1')
        ..setDefault(CalcDefault.lev, '20')
        ..setDefault(CalcDefault.risk, '3')
        ..setDefault(CalcDefault.mmr, '1');
      await _flush();

      // The saved text of each calculator moved, no calculator was opened.
      expect(_saved(store, 'pnl')['fee'], '0.1');
      expect(_saved(store, 'pnl')['margin'], '500');
      expect(_saved(store, 'size')['risk'], '2'); // typed, so it stays
      expect(_saved(store, 'size')['lev'], '20');
      expect(_saved(store, 'size')['fee'], '0.1');
      expect(_saved(store, 'liq')['lev'], '20');
      expect(_saved(store, 'liq')['mmr'], '0.7'); // typed, so it stays
      // And what opens now shows it.
      expect(c.read(calcInputsProvider('pnl'))['fee'], '0.1');
      expect(c.read(calcInputsProvider('liq'))['lev'], '20');
      // A calculator that follows no default is not written.
      expect(store.data.containsKey(calcInputsKey('quick')), isFalse);
      expect(store.data.containsKey(calcInputsKey('pivot')), isFalse);
    });

    test('an ignored value (lev below 1) changes nothing', () async {
      final store = _SpyStore();
      final c = _container(store);
      c.read(calcInputsRetargetProvider);
      c.read(calcInputsProvider('liq'));

      c.read(settingsProvider.notifier).setDefault(CalcDefault.lev, '0.5');
      await _flush();

      expect(c.read(calcInputsProvider('liq'))['lev'], '10');
      expect(store.writes, isEmpty);
    });
  });

  group('Reset all (Python App.reset_all)', () {
    test('puts every calculator back to its defaults and saves that', () {
      final store = _SpyStore();
      final c = _container(store);
      for (final spec in calcSpecs.values) {
        final inputs = c.read(calcInputsProvider(spec.id).notifier);
        _edited(spec).forEach(inputs.set);
      }

      c.read(resetAllInputsProvider)();

      const defaults = Settings();
      for (final spec in calcSpecs.values) {
        expect(
          c.read(calcInputsProvider(spec.id)),
          spec.initialTexts(defaults),
          reason: spec.id,
        );
        expect(_saved(store, spec.id), spec.initialTexts(defaults),
            reason: spec.id);
      }
      // A new start shows the defaults too.
      final again = _container(store);
      for (final spec in calcSpecs.values) {
        expect(
          again.read(calcInputsProvider(spec.id)),
          spec.initialTexts(defaults),
          reason: spec.id,
        );
      }
    });

    test('also resets calculators that were not opened in this session', () {
      final store = _SpyStore({
        calcInputsKey('kelly'): encodeCalcInputs(kellySpec, _edited(kellySpec)),
      });
      final c = _container(store);

      c.read(resetAllInputsProvider)();

      expect(
        _saved(store, 'kelly'),
        kellySpec.initialTexts(const Settings()),
      );
      expect(
        c.read(calcInputsProvider('kelly')),
        kellySpec.initialTexts(const Settings()),
      );
    });

    test('starts from the current defaults and keeps all settings', () {
      final store = _SpyStore({
        'language': 'fa',
        'theme': 'light',
        'default_fee': '0.1',
      });
      final c = _container(store);
      c.read(calcInputsProvider('pnl').notifier).set('fee', '0.3');

      c.read(resetAllInputsProvider)();

      expect(c.read(calcInputsProvider('pnl'))['fee'], '0.1');
      final settings = c.read(settingsProvider);
      expect(settings.language, AppLanguage.fa);
      expect(settings.theme, AppTheme.light);
      expect(_defaultsOf(c).fee, 0.1);
      expect(store.data['language'], 'fa');
      expect(store.data['theme'], 'light');
      expect(store.data['default_fee'], '0.1');
    });
  });

  group('new strings', () {
    final pairs = <(String, String)>[
      (_en.settingsInputs, _fa.settingsInputs),
      (_en.settingsInputsHint, _fa.settingsInputsHint),
      (_en.resetInputs, _fa.resetInputs),
      (_en.resetInputsConfirm, _fa.resetInputsConfirm),
      (_en.resetConfirm, _fa.resetConfirm),
      (_en.cancelLabel, _fa.cancelLabel),
      (_en.resetInputsDone, _fa.resetInputsDone),
    ];

    test('exist in English and Persian, each in its own script', () {
      for (final (en, fa) in pairs) {
        expect(en.trim(), isNotEmpty);
        expect(fa.trim(), isNotEmpty);
        expect(fa, isNot(en), reason: en);
        expect(_persianLetters.hasMatch(en), isFalse, reason: en);
        expect(_persianLetters.hasMatch(fa), isTrue, reason: fa);
      }
    });

    test('plain tone: no exclamation mark, no please', () {
      for (final (en, fa) in pairs) {
        expect(en, isNot(contains('!')), reason: en);
        expect(fa, isNot(contains('!')), reason: fa);
        expect(en.toLowerCase(), isNot(contains('please')), reason: en);
      }
    });
  });

  group('a calculator screen saves and restores its inputs', () {
    ThemeData theme(Locale locale) => buildTheme(Brightness.dark, locale)
        .copyWith(platform: TargetPlatform.linux);

    Future<void> pumpScreen(
      WidgetTester tester,
      KeyValueStore store,
      Locale locale,
      String id,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          // A new key is a new start: a fresh container on the same store.
          key: UniqueKey(),
          overrides: [
            keyValueStoreProvider.overrideWithValue(store),
            localeProvider.overrideWith((ref) => locale),
          ],
          child: MaterialApp(
            locale: locale,
            supportedLocales: _locales,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: theme(locale),
            darkTheme: theme(locale),
            home: Scaffold(
              body: CalculatorScreen(key: ValueKey('calc-$id'), id: id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder field(String key) => find.descendant(
          of: find.byKey(CalculatorScreen.inputKey(key)),
          matching: find.byType(TextField),
        );

    String text(WidgetTester tester, String key) =>
        tester.widget<TextField>(field(key)).controller!.text;

    Future<void> type(WidgetTester tester, String key, String value) async {
      await tester.enterText(field(key), value);
      await tester.pump();
    }

    Finder hero(String value) => find.descendant(
          of: find.byKey(CalculatorScreen.heroKey),
          matching: find.text(value),
        );

    for (final locale in _locales) {
      final tag = locale.languageCode;
      final s = S(locale);

      testWidgets('what was typed is there after a restart ($tag)',
          (tester) async {
        final store = MemoryKeyValueStore();
        await pumpScreen(tester, store, locale, 'pnl');
        await type(tester, 'margin', '1000');
        await type(tester, 'lev', '10');
        await type(tester, 'entry', '100');
        await type(tester, 'exit', '110');
        await tester.tap(find.text(s.calcText('choice.short')));
        await tester.pump();

        await pumpScreen(tester, store, locale, 'pnl');

        expect(text(tester, 'margin'), '1000');
        expect(text(tester, 'lev'), '10');
        expect(text(tester, 'entry'), '100');
        expect(text(tester, 'exit'), '110');
        expect(text(tester, 'fee'), '0.05');
        // The Short side came back too (and with it a different result).
        final c = ProviderScope.containerOf(
          tester.element(find.byType(CalculatorScreen)),
        );
        expect(c.read(calcInputsProvider('pnl'))['side'], 'Short');
        expect(hero('+989.50'), findsNothing);
      });

      testWidgets('Clear is saved: the next start shows the defaults ($tag)',
          (tester) async {
        final store = MemoryKeyValueStore();
        await pumpScreen(tester, store, locale, 'pnl');
        await type(tester, 'margin', '1000');
        await type(tester, 'fee', '0.3');
        await tester.tap(find.byKey(CalculatorScreen.clearKey));
        await tester.pump();
        expect(text(tester, 'margin'), '');

        await pumpScreen(tester, store, locale, 'pnl');

        expect(text(tester, 'margin'), '');
        expect(text(tester, 'lev'), '1');
        expect(text(tester, 'fee'), '0.05');
      });

      testWidgets('an unreadable saved value opens the defaults ($tag)',
          (tester) async {
        final store = MemoryKeyValueStore({
          calcInputsKey('pnl'): '[[[',
          calcInputsKey('quick'): '{"inv": 5, "pct": "10"}',
        });

        await pumpScreen(tester, store, locale, 'pnl');
        expect(text(tester, 'lev'), '1');
        expect(tester.takeException(), isNull);

        await pumpScreen(tester, store, locale, 'quick');
        // A string for a known input is kept, a number is not.
        expect(text(tester, 'inv'), '');
        expect(text(tester, 'pct'), '10');
      });

      testWidgets('the calculators keep their own inputs ($tag)',
          (tester) async {
        final store = MemoryKeyValueStore();
        await pumpScreen(tester, store, locale, 'quick');
        await type(tester, 'inv', '2500');

        await pumpScreen(tester, store, locale, 'size');
        expect(text(tester, 'bal'), '');
        await type(tester, 'bal', '9000');

        await pumpScreen(tester, store, locale, 'quick');
        expect(text(tester, 'inv'), '2500');
        await pumpScreen(tester, store, locale, 'size');
        expect(text(tester, 'bal'), '9000');
      });
    }
  });

  group('the app saves inputs and Settings resets them', () {
    Future<void> pumpApp(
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

    Future<void> openSettings(WidgetTester tester, S s, double width) async {
      final label = width < 840 ? s.navShortSettings : s.navSettings;
      await tester.tap(find.widgetWithText(NavTarget, label));
      await tester.pumpAndSettle();
    }

    Future<void> openCalculators(WidgetTester tester, S s) async {
      await tester.tap(find.widgetWithText(NavTarget, s.navCalculators));
      await tester.pumpAndSettle();
    }

    Future<void> openCalc(WidgetTester tester, String id) async {
      await tester.tap(find.byKey(ValueKey('index-row-$id')));
      await tester.pumpAndSettle();
    }

    String fieldText(WidgetTester tester, String key) => tester
        .widget<TextField>(
          find.descendant(
            of: find.byKey(CalculatorScreen.inputKey(key)),
            matching: find.byType(TextField),
          ),
        )
        .controller!
        .text;

    testWidgets('typing in a calculator is saved and survives a restart',
        (tester) async {
      const s = _en;
      final store = MemoryKeyValueStore();
      await pumpApp(tester, store);
      await openCalc(tester, 'pnl');
      await tester.enterText(
        find.descendant(
          of: find.byKey(CalculatorScreen.inputKey('margin')),
          matching: find.byType(TextField),
        ),
        '1000',
      );
      await tester.pump();
      expect(_saved(store, 'pnl')['margin'], '1000');

      await pumpApp(tester, store);
      await openCalc(tester, 'pnl');
      expect(fieldText(tester, 'margin'), '1000');
      expect(find.text(s.calcTitle('pnl')), findsWidgets);
    });

    testWidgets(
        'a default changed in Settings reaches a saved input of a '
        'calculator that was not opened', (tester) async {
      const s = _en;
      final store = MemoryKeyValueStore({
        calcInputsKey('pnl'): encodeCalcInputs(
          pnlSpec,
          {...pnlSpec.initialTexts(const Settings()), 'margin': '500'},
        ),
      });
      await pumpApp(tester, store);
      await openSettings(tester, s, 1280);

      await tester.enterText(
        find.descendant(
          of: find.byKey(SettingsScreen.defaultFieldKey(CalcDefault.fee)),
          matching: find.byType(TextField),
        ),
        '0.1',
      );
      await tester.pumpAndSettle();

      await openCalculators(tester, s);
      await openCalc(tester, 'pnl');
      expect(fieldText(tester, 'fee'), '0.1');
      expect(fieldText(tester, 'margin'), '500');
      expect(_saved(store, 'pnl')['fee'], '0.1');
    });

    for (final locale in _locales) {
      final tag = locale.languageCode;
      final s = S(locale);

      testWidgets('Reset all asks in place, Cancel keeps, Reset clears ($tag)',
          (tester) async {
        final typed = {...pnlSpec.initialTexts(const Settings(fee: 0.1))};
        typed['margin'] = '1000';
        typed['entry'] = '100';
        final saved = encodeCalcInputs(pnlSpec, typed);
        final store = MemoryKeyValueStore({
          'language': tag,
          'theme': 'light',
          'default_fee': '0.1',
          calcInputsKey('pnl'): saved,
          calcInputsKey('kelly'):
              encodeCalcInputs(kellySpec, _edited(kellySpec)),
        });
        await pumpApp(tester, store);
        await openSettings(tester, s, 1280);

        // Idle: one text button, the hint, no question.
        expect(find.byKey(SettingsScreen.resetKey), findsOneWidget);
        expect(find.text(s.resetInputs), findsOneWidget);
        expect(find.text(s.settingsInputsHint), findsOneWidget);
        expect(find.text(s.resetInputsConfirm), findsNothing);

        // Ask: the question and two buttons replace the row, no dialog.
        await tester.tap(find.byKey(SettingsScreen.resetKey));
        await tester.pumpAndSettle();
        expect(find.text(s.resetInputsConfirm), findsOneWidget);
        expect(find.byKey(SettingsScreen.resetConfirmKey), findsOneWidget);
        expect(find.byKey(SettingsScreen.resetCancelKey), findsOneWidget);
        expect(find.text(s.resetConfirm), findsOneWidget);
        expect(find.text(s.cancelLabel), findsOneWidget);
        expect(find.byKey(SettingsScreen.resetKey), findsNothing);
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        // Nothing changed yet.
        expect(store.data[calcInputsKey('pnl')], saved);

        // Cancel: back to the button, the inputs are as they were.
        await tester.tap(find.byKey(SettingsScreen.resetCancelKey));
        await tester.pumpAndSettle();
        expect(find.byKey(SettingsScreen.resetKey), findsOneWidget);
        expect(find.text(s.resetInputsConfirm), findsNothing);
        expect(find.text(s.resetInputsDone), findsNothing);
        expect(store.data[calcInputsKey('pnl')], saved);

        // Ask again and confirm.
        await tester.tap(find.byKey(SettingsScreen.resetKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(SettingsScreen.resetConfirmKey));
        await tester.pumpAndSettle();

        expect(find.text(s.resetInputsDone), findsOneWidget);
        expect(find.text(s.resetInputsConfirm), findsNothing);
        expect(find.byKey(SettingsScreen.resetKey), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        const defaults = Settings(fee: 0.1);
        expect(_saved(store, 'pnl'), pnlSpec.initialTexts(defaults));
        expect(_saved(store, 'kelly'), kellySpec.initialTexts(defaults));
        // Language, theme and the defaults are not inputs: they stay.
        expect(store.data['language'], tag);
        expect(store.data['theme'], 'light');
        expect(store.data['default_fee'], '0.1');
        expect(tester.takeException(), isNull);

        // The calculators show the defaults.
        await openCalculators(tester, s);
        await openCalc(tester, 'pnl');
        expect(fieldText(tester, 'margin'), '');
        expect(fieldText(tester, 'entry'), '');
        expect(fieldText(tester, 'fee'), '0.1');
      });

      for (final width in [360.0, 840.0, 1280.0]) {
        testWidgets('Reset all: no overflow at $width ($tag)', (tester) async {
          final store = MemoryKeyValueStore({'language': tag});
          await pumpApp(tester, store, width: width);
          await openSettings(tester, s, width);
          expect(tester.takeException(), isNull, reason: 'idle');

          await tester.tap(find.byKey(SettingsScreen.resetKey));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'asking');
          final screen = tester.getRect(find.byType(SettingsScreen));
          final row = tester.getRect(find.byKey(SettingsScreen.resetRowKey));
          expect(row.left, greaterThanOrEqualTo(screen.left));
          expect(row.right, lessThanOrEqualTo(screen.right));
          for (final key in [
            SettingsScreen.resetConfirmKey,
            SettingsScreen.resetCancelKey,
          ]) {
            final b = tester.getRect(find.byKey(key));
            expect(b.left, greaterThanOrEqualTo(screen.left), reason: '$key');
            expect(b.right, lessThanOrEqualTo(screen.right), reason: '$key');
          }

          await tester.tap(find.byKey(SettingsScreen.resetConfirmKey));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'done');
          expect(find.text(s.resetInputsDone), findsOneWidget);
        });
      }

      testWidgets('Reset all follows the reading direction ($tag)',
          (tester) async {
        final store = MemoryKeyValueStore({'language': tag});
        await pumpApp(tester, store);
        await openSettings(tester, s, 1280);
        await tester.tap(find.byKey(SettingsScreen.resetKey));
        await tester.pumpAndSettle();

        final row = tester.getRect(find.byKey(SettingsScreen.resetRowKey));
        final question = tester.getRect(find.text(s.resetInputsConfirm));
        final confirm =
            tester.getRect(find.byKey(SettingsScreen.resetConfirmKey));
        final cancel =
            tester.getRect(find.byKey(SettingsScreen.resetCancelKey));
        if (locale.languageCode == 'fa') {
          expect(row.right - question.right, lessThan(row.width / 2));
          // Reset first, Cancel after it, towards the left.
          expect(confirm.center.dx, greaterThan(cancel.center.dx));
        } else {
          expect(question.left - row.left, lessThan(row.width / 2));
          expect(confirm.center.dx, lessThan(cancel.center.dx));
        }
      });
    }
  });
}
