import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calc_evaluation.dart';
import 'package:trader_calc_app/features/calculators/calc_inputs_storage.dart';
import 'package:trader_calc_app/features/calculators/calc_providers.dart';
import 'package:trader_calc_app/features/calculators/calc_runner.dart';
import 'package:trader_calc_app/features/calculators/calc_spec.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';
import 'package:trader_calc_app/l10n/calc_texts.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/shell/nav_rail.dart';
import 'package:trader_calc_app/shell/nav_section.dart';
import 'package:trader_calc_app/shell/workspace.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_calc_app/widgets/widgets.dart';
import 'package:trader_core/trader_core.dart';

const _locales = [Locale('en'), Locale('fa')];
const _en = S(Locale('en'));
const _fa = S(Locale('fa'));
final _persian = RegExp(r'[\u0600-\u06FF]');

// ---- golden ---------------------------------------------------------------

/// `<repo>/golden`, found by walking up from the test directory.
Directory _goldenDir() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    final g = Directory('${dir.path}${Platform.pathSeparator}golden');
    if (File('${g.path}${Platform.pathSeparator}mc_full.json').existsSync()) {
      return g;
    }
    dir = dir.parent;
  }
  throw StateError('golden/ not found from ${Directory.current.path}');
}

/// The cases of golden/mc_full.json (c_mc end to end).
List<Map<String, dynamic>> _mcFull() => (jsonDecode(File(
      '${_goldenDir().path}${Platform.pathSeparator}mc_full.json',
    ).readAsStringSync()) as List)
        .cast<Map<String, dynamic>>();

/// The text a field holds for a golden input (blank for null).
String _textOf(Object? v) => v == null ? '' : (v as num).toDouble().toString();

Map<String, String> _textsOf(Map<String, dynamic> input) => {
      for (final f in mcSpec.inputs) f.key: _textOf(input[f.key]),
    };

/// Golden case 1 as the map the core takes.
Map<String, Object?> _values1() => {
      'start': 10000.0,
      'wr': 45.0,
      'rr': 2.0,
      'risk': 1.0,
      'n': 100.0,
      'sims': 100.0,
      'dd': 20.0,
      'seed': 7.0,
    };

// ---- a runner the test controls ---------------------------------------------

/// Stands in for the isolate: every call waits until the test releases it,
/// then answers with what the real core returns for those inputs. Releasing
/// calls out of order is how the tests make an old answer arrive late.
class _ManualRunner {
  /// The id of every call. Checked by the tests afterwards: an `expect`
  /// inside `call` runs while `tester.pump` is flushing microtasks and
  /// clashes with its guard.
  final List<String> ids = [];
  final List<Map<String, Object?>> calls = [];
  final List<Completer<CalcOutcome>> _waiting = [];

  Future<CalcOutcome> call(
    String id,
    Map<String, Object?> values,
    Settings settings,
  ) {
    ids.add(id);
    calls.add(values);
    final c = Completer<CalcOutcome>();
    _waiting.add(c);
    return c.future;
  }

  void release(int i) => _waiting[i]
      .complete(runCalcById(monteCarloId, calls[i], const Settings()));

  void fail(int i, Object error) => _waiting[i].completeError(error);
}

/// Answers at once (for tests that only look at the layout).
Future<CalcOutcome> _runNow(
  String id,
  Map<String, Object?> values,
  Settings settings,
) async =>
    runCalcById(id, values, settings);

class _SpyStore extends MemoryKeyValueStore {
  final List<String> writes = [];

  @override
  Future<void> writeString(String key, String value) {
    writes.add(key);
    return super.writeString(key, value);
  }
}

/// A container with the simulator open: it listens to the result the way the
/// screen watches it, so the providers exist (a container alone is lazy).
ProviderContainer _container(_ManualRunner runner, [KeyValueStore? store]) =>
    ProviderContainer(
      overrides: [
        calcRunnerProvider.overrideWithValue(runner.call),
        keyValueStoreProvider.overrideWithValue(store ?? MemoryKeyValueStore()),
      ],
    )..listen(calcEvaluationProvider(monteCarloId), (_, __) {});

/// Disposes [c], then lets the zero-length timer fire that Riverpod uses to
/// schedule a refresh when there is no widget tree.
Future<void> _close(WidgetTester tester, ProviderContainer c) async {
  c.dispose();
  await tester.pump(Duration.zero);
}

CalcEvaluation _eval(ProviderContainer c) =>
    c.read(calcEvaluationProvider(monteCarloId));

/// Starts the clock of the test (the container tests have no widget).
Future<void> _start(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

// ---- widgets ----------------------------------------------------------------

ThemeData _theme(Locale locale) => buildTheme(Brightness.dark, locale)
    .copyWith(platform: TargetPlatform.linux);

Widget _app(Locale locale, Widget home) => MaterialApp(
      locale: locale,
      supportedLocales: _locales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _theme(locale),
      darkTheme: _theme(locale),
      home: home,
    );

void _size(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// The simulator screen on its own. It never settles while a run is on its
/// way (the loading line moves), so the tests pump instead of settling.
Future<void> _pumpScreen(
  WidgetTester tester,
  Locale locale,
  _ManualRunner runner, {
  double width = 1280,
}) async {
  _size(tester, width);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localeProvider.overrideWith((ref) => locale),
        calcRunnerProvider.overrideWithValue(runner.call),
      ],
      child: _app(
        locale,
        const Scaffold(
          body: CalculatorScreen(
            key: ValueKey('calc-$monteCarloId'),
            id: monteCarloId,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Finder _field(String key) => find.descendant(
      of: find.byKey(CalculatorScreen.inputKey(key)),
      matching: find.byType(TextField),
    );

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_field(key), text);
  await tester.pump();
}

Finder _hero(String text) => find.descendant(
      of: find.byKey(CalculatorScreen.heroKey),
      matching: find.text(text),
    );

Finder _inRow(int output, String text) => find.descendant(
      of: find.byKey(CalculatorScreen.rowKey(output)),
      matching: find.text(text),
    );

Color? _color(WidgetTester tester, Finder f) =>
    tester.widget<Text>(f).style?.color;

TraderColors _colors(WidgetTester tester) =>
    tester.element(find.byType(CalculatorScreen)).colors;

/// A pause in typing: the debounce is over and the run has started.
Future<void> _afterDebounce(WidgetTester tester) async {
  await tester.pump(slowDebounce);
  await tester.pump();
}

void main() {
  group('spec', () {
    test('mc is a screen of the Simulator, not one of the 13 calculators', () {
      expect(calcSpecs.length, 13);
      expect(calcSpecs.containsKey(monteCarloId), isFalse);
      expect(simulatorSpecs.keys, [monteCarloId]);
      expect(screenSpecs.length, 14);
      expect(screenSpecs[monteCarloId], same(mcSpec));
      expect(mcSpec.id, 'mc');
    });

    test('only the Monte Carlo screen is slow', () {
      expect([
        for (final s in screenSpecs.values)
          if (s.slow) s.id,
      ], [
        monteCarloId
      ]);
    });

    test('inputs, defaults and required keys are the Python ones', () {
      expect([for (final f in mcSpec.inputs) f.key],
          ['start', 'wr', 'rr', 'risk', 'n', 'sims', 'dd', 'seed']);
      // Python: 10000, 45, 2, @risk, 100, 300, 20, 7.
      expect(mcSpec.initialTexts(const Settings()), {
        'start': '10000',
        'wr': '45',
        'rr': '2',
        'risk': '1',
        'n': '100',
        'sims': '300',
        'dd': '20',
        'seed': '7',
      });
      // The risk follows the default of Settings.
      expect(
        mcSpec.initialTexts(const Settings(risk: 2.5))['risk'],
        '2.5',
      );
      // Python req: everything but the seed.
      expect(mcSpec.requiredKeys,
          ['start', 'wr', 'rr', 'risk', 'n', 'sims', 'dd']);
      expect(mcSpec.outputs.length, 8);
      expect(mcSpec.hero, 0);
    });

    test('units are in the unit slot, not in the label', () {
      final units = {
        for (final f in mcSpec.inputs.whereType<NumberInput>()) f.key: f.unit,
      };
      expect(units['wr'], '%');
      expect(units['risk'], '%');
      expect(units['dd'], '%');
      expect(units['start'], '');
      expect(units['seed'], '');
    });

    test('the colour budget: the hero and at most three rows', () {
      expect(mcSpec.emphasis, [1, 4, 7]);
      expect(1 + mcSpec.emphasis.length, lessThanOrEqualTo(4));
      expect(mcSpec.emphasis, isNot(contains(mcSpec.hero)));
    });

    test('the seed is optional, a blank one still runs', () {
      final texts = mcSpec.initialTexts(const Settings())..['seed'] = '';
      final p = prepareCalc(mcSpec, texts, const Settings());
      expect(p.ready, isTrue);
      expect(p.values['seed'], isNull);
      final field = mcSpec.inputs.whereType<NumberInput>().last;
      expect(field.key, 'seed');
      expect(field.optional, isTrue);
    });
  });

  group('texts (en and fa)', () {
    test('every text key of the spec exists in both languages', () {
      final keys = <String>[
        '${mcSpec.id}.sub',
        ...mcSpec.outputs,
        for (final f in mcSpec.inputs) f.labelKey,
      ];
      for (final k in keys) {
        expect(calcTextsEn, contains(k), reason: k);
        expect(calcTextsFa, contains(k), reason: k);
        expect(_persian.hasMatch(calcTextsEn[k]!), isFalse, reason: k);
        expect(_persian.hasMatch(calcTextsFa[k]!), isTrue, reason: k);
      }
      expect(_en.calcSubtitle('mc'), isNot('mc.sub'));
      expect(_fa.calcSubtitle('mc'), isNot('mc.sub'));
    });

    test('the title is in both languages', () {
      expect(_en.calcTitle('mc'), 'Monte Carlo');
      expect(_fa.calcTitle('mc'), isNot('mc'));
      expect(_persian.hasMatch(_fa.calcTitle('mc')), isTrue);
    });

    test('the Python labels', () {
      expect(_en.calcText('mc.in.rr'), 'Reward : Risk (avg win in R)');
      expect(_en.calcText('mc.out.median'), 'Median final balance');
      expect(_en.calcText('mc.out.bad'), 'Bad luck (5th pct)');
      expect(_en.calcText('mc.out.good'), 'Good luck (95th pct)');
      expect(_en.calcText('mc.out.exp'), 'Expectancy / trade');
    });

    test('the Latin R of the reward label is isolated in Persian', () {
      final fa = _fa.calcText('mc.in.rr');
      expect(fa, contains('\u2066R\u2069'));
    });

    test('Calculating… exists in both languages', () {
      expect(_en.calculating, 'Calculating…');
      expect(_persian.hasMatch(_fa.calculating), isTrue);
    });

    test('the dynamic label and the verdicts have both languages', () {
      const label = Msg('mc.dd_label', ['20']);
      expect(_en.msg(label), 'Chance of a -20% drawdown');
      expect(_persian.hasMatch(_fa.msg(label)), isTrue);
      for (final m in const [
        Msg('mc.negative', ['-0.10']),
        Msg('mc.hit', ['20', '60']),
        Msg('mc.positive', ['+0.35', '99']),
        Msg('mc.check'),
        Msg('mc.range'),
        Msg('mc.too_large'),
      ]) {
        expect(_persian.hasMatch(_fa.msg(m)), isTrue, reason: m.key);
      }
    });
  });

  group('golden through the spec path (golden/mc_full.json)', () {
    test('cells, tones, verdict and label of every case', () {
      final cases = _mcFull();
      expect(cases.length, 5);
      for (final c in cases) {
        final input = c['in'] as Map<String, dynamic>;
        final e = evaluateCalc(mcSpec, _textsOf(input), const Settings());
        final reason = '$input';
        final out = c['out'];
        if (out is String) {
          expect((e.outcome! as CalcMessage).message, out, reason: reason);
          continue;
        }
        final cells = e.cells!.cells;
        final want = out as List;
        expect(cells.length, want.length, reason: reason);
        for (var i = 0; i < cells.length; i++) {
          expect(cells[i].text, (want[i] as List)[0], reason: reason);
          expect(cells[i].tone.name, (want[i] as List)[1], reason: reason);
        }
        final ctx = c['ctx'] as Map<String, dynamic>;
        expect(e.cells!.ctx['verdict'], ctx['verdict'], reason: reason);
        expect(e.cells!.ctx['labels'], ctx['labels'], reason: reason);
      }
    });

    test('a blank required input and an invalid one never run the core', () {
      final texts = mcSpec.initialTexts(const Settings());
      expect(
        evaluateCalc(mcSpec, {...texts, 'start': ''}, const Settings()).missing,
        ['start'],
      );
      expect(
        evaluateCalc(mcSpec, {...texts, 'wr': 'abc'}, const Settings()).invalid,
        {'wr'},
      );
    });

    test('runCalcById still runs the 13 calculators and refuses unknown ids',
        () {
      final out = runCalcById(
        'quick',
        {'inv': 1000.0, 'pct': 10.0, 'cur': null},
        const Settings(),
      );
      expect(out, isA<CalcCells>());
      expect(
        () => runCalcById('nope', const {}, const Settings()),
        throwsA(isA<UnimplementedError>()),
      );
    });
  });

  group('off the UI thread', () {
    test('the app runs the core on an isolate', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(calcRunnerProvider), same(runCalcOffThread));
    });

    test('the isolate answers like a direct call', () async {
      final direct = runCalcById(monteCarloId, _values1(), const Settings());
      final remote = await runCalcOffThread(
        monteCarloId,
        _values1(),
        const Settings(),
      );
      expect(remote, isNot(same(direct)));
      final a = direct as CalcCells;
      final b = remote as CalcCells;
      expect(b.cells, a.cells);
      expect(b.ctx, a.ctx);
      expect(b.verdictMsg, a.verdictMsg);
      expect(b.labelMsgs, a.labelMsgs);
      expect(b.cells.first.text, '14,026.31');
    });

    test('a validation message comes back from the isolate too', () async {
      final remote = await runCalcOffThread(
        monteCarloId,
        {..._values1(), 'start': 0.0},
        const Settings(),
      );
      expect(remote, isA<CalcMessage>());
      expect((remote as CalcMessage).msg, const Msg('mc.check'));
    });
  });

  group('SlowCalcController (debounce, stale results)', () {
    testWidgets('opening runs at once and shows no number until it is back',
        (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);

      expect(_eval(c).calculating, isTrue);
      expect(_eval(c).cells, isNull);
      await tester.pump(); // the first run starts without any waiting
      expect(runner.calls, hasLength(1));
      expect(runner.calls.single['sims'], 300.0);
      expect(runner.ids, [monteCarloId]);
      expect(runner.calls.single['seed'], 7.0);
      expect(_eval(c).calculating, isTrue);

      runner.release(0);
      await tester.pump();
      expect(_eval(c).calculating, isFalse);
      expect(_eval(c).cells!.cells, hasLength(8));
      await _close(tester, c);
    });

    testWidgets('a change waits 220 ms and drops the old result at once',
        (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();
      runner.release(0);
      await tester.pump();
      expect(_eval(c).cells, isNotNull);

      c.read(calcInputsProvider(monteCarloId).notifier).set('wr', '50');

      // Stale numbers are never shown, not even during the wait.
      expect(_eval(c).cells, isNull);
      expect(_eval(c).calculating, isTrue);
      await tester.pump(const Duration(milliseconds: 219));
      expect(runner.calls, hasLength(1));
      await tester.pump(const Duration(milliseconds: 1));
      expect(runner.calls, hasLength(2));
      expect(runner.calls[1]['wr'], 50.0);

      runner.release(1);
      await tester.pump();
      expect(_eval(c).calculating, isFalse);
      // wr 50 and R:R 2 give +0.50R (wr 45 gave +0.35R).
      expect(_eval(c).cells!.cells[7].text, '+0.50R');
      await _close(tester, c);
    });

    testWidgets('every change restarts the wait', (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();
      runner.release(0);
      await tester.pump();
      final inputs = c.read(calcInputsProvider(monteCarloId).notifier);

      inputs.set('wr', '46');
      await tester.pump(const Duration(milliseconds: 100));
      inputs.set('wr', '47');
      await tester.pump(const Duration(milliseconds: 219));
      expect(runner.calls, hasLength(1), reason: 'still waiting');
      await tester.pump(const Duration(milliseconds: 1));

      expect(runner.calls, hasLength(2));
      expect(runner.calls[1]['wr'], 47.0);
      runner.release(1);
      await tester.pump();
      await _close(tester, c);
    });

    testWidgets('a result that arrives after a newer change is discarded',
        (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();
      expect(runner.calls, hasLength(1)); // the first run, still running

      c.read(calcInputsProvider(monteCarloId).notifier).set('wr', '50');
      // The first answer comes back while the new inputs wait for their turn.
      runner.release(0);
      await tester.pump();
      expect(_eval(c).cells, isNull);
      expect(_eval(c).calculating, isTrue);

      await _afterDebounce(tester);
      expect(runner.calls, hasLength(2));
      runner.release(1);
      await tester.pump();
      expect(_eval(c).cells!.cells[7].text, '+0.50R');
      await _close(tester, c);
    });

    testWidgets(
        'an answer to the older run is discarded while a newer one runs',
        (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();
      runner.release(0);
      await tester.pump();
      final inputs = c.read(calcInputsProvider(monteCarloId).notifier);

      inputs.set('wr', '50');
      await _afterDebounce(tester); // run 1 starts
      inputs.set('wr', '40');
      await _afterDebounce(tester); // run 2 starts
      expect(runner.calls, hasLength(3));

      runner.release(2);
      await tester.pump();
      expect(_eval(c).cells!.cells[7].text, '+0.20R'); // 0.4 * 2 - 0.6
      // The slower, older run answers last and must not replace it.
      runner.release(1);
      await tester.pump();
      expect(_eval(c).cells!.cells[7].text, '+0.20R');
      await _close(tester, c);
    });

    testWidgets('an invalid number blanks at once and nothing runs',
        (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump(); // run 0 is in flight

      c.read(calcInputsProvider(monteCarloId).notifier).set('wr', 'abc');

      expect(_eval(c).invalid, {'wr'});
      expect(_eval(c).calculating, isFalse);
      expect(_eval(c).cells, isNull);
      runner.release(0); // the answer to the old inputs
      await tester.pump(const Duration(milliseconds: 500));
      expect(_eval(c).invalid, {'wr'});
      expect(_eval(c).cells, isNull);
      expect(runner.calls, hasLength(1));
      await _close(tester, c);
    });

    testWidgets('a missing required input blanks it, a blank seed runs',
        (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();
      runner.release(0);
      await tester.pump();
      final inputs = c.read(calcInputsProvider(monteCarloId).notifier);

      inputs.set('start', '');
      expect(_eval(c).missing, ['start']);
      expect(_eval(c).cells, isNull);
      await tester.pump(const Duration(milliseconds: 500));
      expect(runner.calls, hasLength(1));

      inputs
        ..set('start', '10000')
        ..set('seed', '');
      expect(_eval(c).calculating, isTrue);
      await _afterDebounce(tester);
      expect(runner.calls, hasLength(2));
      expect(runner.calls[1]['seed'], isNull);
      runner.release(1);
      await tester.pump();
      expect(_eval(c).cells, isNotNull);
      await _close(tester, c);
    });

    testWidgets('a core message is the outcome, not a result', (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();
      runner.release(0);
      await tester.pump();

      c.read(calcInputsProvider(monteCarloId).notifier).set('wr', '100');
      await _afterDebounce(tester);
      runner.release(1);
      await tester.pump();

      final e = _eval(c);
      expect(e.calculating, isFalse);
      expect(e.cells, isNull);
      expect((e.outcome! as CalcMessage).msg, const Msg('mc.check'));
      await _close(tester, c);
    });

    testWidgets('Clear starts a run with the defaults', (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();
      runner.release(0);
      await tester.pump();
      final inputs = c.read(calcInputsProvider(monteCarloId).notifier)
        ..set('wr', '50');
      await _afterDebounce(tester);
      runner.release(1);
      await tester.pump();

      inputs.clear();

      expect(_eval(c).calculating, isTrue);
      await _afterDebounce(tester);
      expect(runner.calls, hasLength(3));
      expect(runner.calls[2]['wr'], 45.0);
      await _close(tester, c);
    });

    testWidgets('disposing while it runs is safe', (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();
      expect(runner.calls, hasLength(1));

      c.read(calcInputsProvider(monteCarloId).notifier).set('wr', '50');
      c.dispose(); // the timer is cancelled, the run is orphaned
      runner.release(0);
      await tester.pump(const Duration(milliseconds: 500));

      expect(runner.calls, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failing run ends the loading with the generic notice',
        (tester) async {
      await _start(tester);
      final runner = _ManualRunner();
      final c = _container(runner);
      await tester.pump();

      runner.fail(0, StateError('isolate died'));
      await tester.pump();

      final e = _eval(c);
      expect(e.calculating, isFalse);
      expect(e.outcome, isA<CalcRaised>());
      expect(_en.noticeText(e.outcome!), _en.msg(const Msg('page.raised')));
      // The failure is reported, not swallowed.
      expect(tester.takeException(), isA<StateError>());
      await _close(tester, c);
    });
  });

  group('inputs (saved, retargeted, reset)', () {
    test('typing saves the inputs of mc under their own key', () {
      final store = _SpyStore();
      final c = ProviderContainer(
        overrides: [keyValueStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      expect(c.read(calcInputsProvider(monteCarloId)),
          mcSpec.initialTexts(const Settings()));
      expect(store.writes, isEmpty, reason: 'opening writes nothing');

      c.read(calcInputsProvider(monteCarloId).notifier)
        ..set('start', '25000')
        ..set('seed', '42');

      expect(store.writes, [
        calcInputsKey(monteCarloId),
        calcInputsKey(monteCarloId),
      ]);
      expect(calcInputsKey(monteCarloId), 'inputs_mc');
      final saved = jsonDecode(store.data[calcInputsKey(monteCarloId)]!) as Map;
      expect(saved['start'], '25000');
      expect(saved['seed'], '42');
      expect(saved.keys.toList(), [for (final f in mcSpec.inputs) f.key]);

      // A new start shows what was saved.
      final again = ProviderContainer(
        overrides: [keyValueStoreProvider.overrideWithValue(store)],
      );
      addTearDown(again.dispose);
      final texts = again.read(calcInputsProvider(monteCarloId));
      expect(texts['start'], '25000');
      expect(texts['seed'], '42');
      expect(texts['wr'], '45');
    });

    test('the risk default of Settings reaches mc, a typed risk stays',
        () async {
      final store = _SpyStore();
      final c = ProviderContainer(
        overrides: [keyValueStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      c.read(calcInputsRetargetProvider);
      expect(c.read(calcInputsProvider(monteCarloId))['risk'], '1');

      c.read(settingsProvider.notifier).setDefault(CalcDefault.risk, '2');
      await Future<void>.delayed(Duration.zero);
      expect(c.read(calcInputsProvider(monteCarloId))['risk'], '2');

      c.read(calcInputsProvider(monteCarloId).notifier).set('risk', '0.5');
      c.read(settingsProvider.notifier).setDefault(CalcDefault.risk, '3');
      await Future<void>.delayed(Duration.zero);
      expect(c.read(calcInputsProvider(monteCarloId))['risk'], '0.5');
    });

    test('Reset all inputs also resets mc', () {
      final store = _SpyStore();
      final c = ProviderContainer(
        overrides: [keyValueStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      c.read(calcInputsProvider(monteCarloId).notifier)
        ..set('start', '1')
        ..set('sims', '10');

      c.read(resetAllInputsProvider)();

      final defaults = mcSpec.initialTexts(const Settings());
      expect(c.read(calcInputsProvider(monteCarloId)), defaults);
      final saved = Map<String, String>.from(
        jsonDecode(store.data[calcInputsKey(monteCarloId)]!) as Map,
      );
      expect(saved, defaults);
    });
  });

  group('the screen', () {
    for (final locale in _locales) {
      final s = S(locale);
      final tag = locale.languageCode;

      for (final width in [360.0, 840.0, 1280.0]) {
        testWidgets('$tag $width: the Simulator section opens the screen',
            (tester) async {
          _size(tester, width);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                localeProvider.overrideWith((ref) => locale),
                calcRunnerProvider.overrideWithValue(_runNow),
              ],
              child: const TraderCalcApp(),
            ),
          );
          await tester.pumpAndSettle();

          final target = width < 840
              ? find.text(NavSection.simulator.shortLabel(s))
              : find.descendant(
                  of: find.byType(NavRail),
                  matching: find.text(s.navSimulator),
                );
          await tester.tap(target);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(CalculatorScreen), findsOneWidget);
          expect(find.byType(SectionPlaceholder), findsNothing);
          expect(find.text(s.calcTitle('mc')), findsOneWidget);
          expect(find.text(s.calcSubtitle('mc')), findsOneWidget);
          for (final f in mcSpec.inputs) {
            expect(find.byKey(CalculatorScreen.inputKey(f.key)), findsOneWidget,
                reason: f.key);
          }
          expect(find.byKey(CalculatorScreen.heroKey), findsOneWidget);
          for (var i = 1; i < mcSpec.outputs.length; i++) {
            expect(find.byKey(CalculatorScreen.rowKey(i)), findsOneWidget,
                reason: 'row $i');
          }
          // It is not in the index: no link back.
          expect(find.byKey(BackToIndexLink.backKey), findsNothing);
          // The default inputs ran: the hero is a number, not a dash.
          expect(find.byKey(CalculatorScreen.loadingKey), findsNothing);
          expect(_hero(emptyDash), findsNothing);
        });
      }

      testWidgets('$tag: loading shows dashes, a line and the caption',
          (tester) async {
        final runner = _ManualRunner();
        await _pumpScreen(tester, locale, runner);

        expect(runner.calls, hasLength(1));
        expect(find.byKey(CalculatorScreen.loadingKey), findsOneWidget);
        expect(find.text(s.calculating), findsOneWidget);
        expect(find.byType(LoadingLine), findsOneWidget);
        expect(tester.getSize(find.byType(LoadingLine)).height, 1);
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 1; i < mcSpec.outputs.length; i++) {
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        // No verdict and no notice while it runs.
        expect(find.byKey(CalculatorScreen.noticeKey), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(CalculatorScreen.noticeKey),
            matching: find.byType(Text),
          ),
          findsNothing,
        );
        // The fallback label of the drawdown row, as in Python.
        expect(
          find.descendant(
            of: find.byKey(CalculatorScreen.rowKey(4)),
            matching: find.text(s.calcText('mc.out.dd')),
          ),
          findsOneWidget,
        );

        runner.release(0);
        await tester.pump();
        expect(find.byKey(CalculatorScreen.loadingKey), findsNothing);
        expect(find.text(s.calculating), findsNothing);
        expect(find.byType(LoadingLine), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$tag: golden case 1 on the screen, tones on the emphasis',
          (tester) async {
        final runner = _ManualRunner();
        await _pumpScreen(tester, locale, runner);
        // The opening run (300 simulations) is superseded by this one.
        await _type(tester, 'sims', '100');
        expect(find.byKey(CalculatorScreen.loadingKey), findsOneWidget);
        await tester.pump(slowDebounce);
        expect(runner.calls, hasLength(2));

        // The stale answer of the opening run does not show.
        runner.release(0);
        await tester.pump();
        expect(find.byKey(CalculatorScreen.loadingKey), findsOneWidget);
        expect(_hero(emptyDash), findsOneWidget);

        runner.release(1);
        await tester.pump();
        final c = _colors(tester);

        expect(find.byKey(CalculatorScreen.loadingKey), findsNothing);
        expect(_hero('14,026.31'), findsOneWidget);
        expect(_inRow(1, '11,364'), findsOneWidget);
        expect(_inRow(2, '18,377'), findsOneWidget);
        expect(_inRow(3, '99'), findsOneWidget);
        expect(_inRow(4, '0'), findsOneWidget);
        expect(_inRow(7, '+0'), findsOneWidget);
        // Emphasis rows are coloured; the others are neutral.
        expect(_color(tester, _inRow(1, '11,364')), c.pos);
        expect(_color(tester, _inRow(7, '+0')), c.pos);
        expect(_color(tester, _inRow(2, '18,377')), c.text);
        // The dynamic label names the drawdown that was tested.
        expect(
          find.descendant(
            of: find.byKey(CalculatorScreen.rowKey(4)),
            matching: find.text(s.msg(const Msg('mc.dd_label', ['20']))),
          ),
          findsOneWidget,
        );
        final verdict = s.msg(const Msg('mc.positive', ['+0.35', '99']));
        expect(find.text(verdict), findsOneWidget);
        expect(_color(tester, find.text(verdict)), c.pos);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$tag: a changed input blanks the result at once',
          (tester) async {
        final runner = _ManualRunner();
        await _pumpScreen(tester, locale, runner);
        runner.release(0);
        await tester.pump();
        expect(find.byKey(CalculatorScreen.loadingKey), findsNothing);
        expect(_hero(emptyDash), findsNothing);

        await _type(tester, 'wr', '30');

        // Not a single number of the old inputs is left on screen.
        expect(find.byKey(CalculatorScreen.loadingKey), findsOneWidget);
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 1; i < mcSpec.outputs.length; i++) {
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        await tester.pump(slowDebounce);
        runner.release(1);
        await tester.pump();

        // Win rate 30% with R:R 2 is a negative expectancy: -0.10R.
        final c = _colors(tester);
        final verdict = s.msg(const Msg('mc.negative', ['-0.10']));
        expect(find.text(verdict), findsOneWidget);
        expect(_color(tester, find.text(verdict)), c.neg);
        // -0.10R: the true minus and the integer part are the head.
        expect(_color(tester, _inRow(7, '\u22120')), c.neg);
        expect(find.byKey(CalculatorScreen.loadingKey), findsNothing);
      });

      testWidgets('$tag: invalid and missing inputs show no loading',
          (tester) async {
        final runner = _ManualRunner();
        await _pumpScreen(tester, locale, runner);
        runner.release(0);
        await tester.pump();

        await _type(tester, 'start', '');
        expect(find.byKey(CalculatorScreen.loadingKey), findsNothing);
        expect(_hero(emptyDash), findsOneWidget);
        final notice = find.descendant(
          of: find.byKey(CalculatorScreen.noticeKey),
          matching: find.byType(Text),
        );
        expect(
          tester.widget<Text>(notice).data,
          s.msg(Msg('page.enter', [s.calcText('mc.in.start')])),
        );

        await _type(tester, 'start', '10k');
        expect(find.byKey(CalculatorScreen.loadingKey), findsOneWidget);
        await _type(tester, 'wr', 'abc');
        expect(find.byKey(CalculatorScreen.loadingKey), findsNothing);
        expect(_hero(emptyDash), findsOneWidget);
        expect(notice, findsNothing, reason: 'the field says it, not a Notice');
        // Nothing ran for the broken inputs.
        await tester.pump(const Duration(milliseconds: 500));
        expect(runner.calls, hasLength(1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('$tag: Clear shows the loading state and the defaults',
          (tester) async {
        final runner = _ManualRunner();
        await _pumpScreen(tester, locale, runner);
        runner.release(0);
        await tester.pump();
        await _type(tester, 'wr', '30');

        await tester.tap(find.byKey(CalculatorScreen.clearKey));
        await tester.pump();

        final field = tester.widget<TextField>(_field('wr'));
        expect(field.controller!.text, '45');
        expect(find.byKey(CalculatorScreen.loadingKey), findsOneWidget);
        await tester.pump(slowDebounce);
        expect(runner.calls.last['wr'], 45.0);
        runner.release(runner.calls.length - 1);
        await tester.pump();
        expect(find.byKey(CalculatorScreen.loadingKey), findsNothing);
      });
    }
  });

  group('LoadingLine', () {
    Widget host({required bool reduced}) => MaterialApp(
          theme: _theme(const Locale('en')),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: child!,
          ),
          home: const Scaffold(body: LoadingLine()),
        );

    testWidgets('moves, 1 px high, no semantics of its own', (tester) async {
      await tester.pumpWidget(host(reduced: false));
      expect(tester.getSize(find.byType(LoadingLine)).height, 1);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('under reduced motion nothing moves', (tester) async {
      await tester.pumpWidget(host(reduced: true));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('mirrors in RTL without error', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.rtl,
          child: _app(const Locale('fa'), const Scaffold(body: LoadingLine())),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });
  });
}
