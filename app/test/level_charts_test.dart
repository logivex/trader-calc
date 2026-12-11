import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calc_spec.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/calculators/level_chart_data.dart';
import 'package:trader_calc_app/features/calculators/level_charts.dart';
import 'package:trader_calc_app/l10n/calc_texts.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/metrics.dart';
import 'package:trader_core/trader_core.dart';

const _locales = [Locale('en'), Locale('fa')];

/// Width of the chart in the widget tests.
const _chartWidth = 360.0;

Widget _app(Locale locale, Widget home) {
  final theme = buildTheme(Brightness.dark, locale)
      .copyWith(platform: TargetPlatform.linux);
  return MaterialApp(
    locale: locale,
    supportedLocales: _locales,
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: theme,
    darkTheme: theme,
    home: Scaffold(body: home),
  );
}

/// A chart on its own, [width] wide, at the top left.
Future<void> _pumpChart(
  WidgetTester tester,
  Locale locale,
  Widget Function(S s) chart, {
  double width = _chartWidth,
}) async {
  final s = S(locale);
  await tester.pumpWidget(
    _app(
      locale,
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, child: chart(s)),
      ),
    ),
  );
}

CalcCells _cells(Map<String, Object?> ctx) => CalcCells(const [], ctx);

/// The real core result, so the ctx has the shape the screens give.
CalcCells _fib({
  double high = 200,
  double low = 100,
  bool up = true,
  double? cur,
}) =>
    cFib(
      {
        'high': high,
        'low': low,
        'side': up ? 'Up move' : 'Down move',
        'cur': cur,
      },
      const Settings(),
    ) as CalcCells;

CalcCells _pivot({String method = 'Classic'}) => cPivot(
      {'method': method, 'high': 110.0, 'low': 90.0, 'close': 104.0},
      const Settings(),
    ) as CalcCells;

Map<String, Object?> _fibCtx(
  double hi,
  double lo,
  Object? up,
  Object? cur,
) =>
    {
      'fib': <Object?>[hi, lo, up, cur],
    };

/// The Text whose text is exactly [text] (Text.rich included).
Finder _plain(String text) => find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? w.textSpan?.toPlainText()) == text,
      description: 'Text "$text"',
    );

/// [text] inside the fib bar / the pivot ladder (the screen shows the same
/// words and numbers in its inputs and results too).
Finder _inPlot(Key plot, String text) =>
    find.descendant(of: find.byKey(plot), matching: _plain(text));

Rect _rect(WidgetTester tester, Key key) => tester.getRect(find.byKey(key));

/// No two rects of [keys] overlap and all lie inside `0.._chartWidth`.
void _expectApart(WidgetTester tester, Iterable<Key> keys, double width) {
  final rects = [for (final k in keys) _rect(tester, k)];
  for (var i = 0; i < rects.length; i++) {
    expect(rects[i].left, greaterThanOrEqualTo(-0.01), reason: 'label $i');
    expect(rects[i].right, lessThanOrEqualTo(width + 0.01), reason: 'label $i');
    for (var j = i + 1; j < rects.length; j++) {
      expect(rects[i].deflate(0.01).overlaps(rects[j].deflate(0.01)), isFalse,
          reason: 'labels $i and $j');
    }
  }
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Locale locale,
  String id, {
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [localeProvider.overrideWith((ref) => locale)],
      child: _app(locale, CalculatorScreen(key: ValueKey('calc-$id'), id: id)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(CalculatorScreen.inputKey(key)),
      matching: find.byType(TextField),
    ),
    text,
  );
  await tester.pump();
}

void main() {
  // Expected numbers come from the Python formulas of `draw_fib` and
  // `draw_pivot` run on the reference's own `c_fib` and `c_pivot`.
  group('fib data (Python draw_fib)', () {
    test('prices and the position of the current price', () {
      final d = FibChartData.fromCtx(_fib(cur: 130).ctx)!;
      expect([d.high, d.low, d.up, d.current], [200, 100, true, 130]);
      expect(d.price(0), 200);
      expect(d.price(0.382), closeTo(161.8, 1e-9));
      expect(d.price(0.618), closeTo(138.2, 1e-9));
      expect(d.price(1), 100);
      expect(d.nowRatio, closeTo(0.7, 1e-12));

      final down = FibChartData.fromCtx(_fib(up: false, cur: 130).ctx)!;
      expect(down.up, isFalse);
      expect(down.price(0), 100);
      expect(down.price(0.618), closeTo(161.8, 1e-9));
      expect(down.nowRatio, closeTo(0.3, 1e-12));
    });

    test('no current price: no marker', () {
      final d = FibChartData.fromCtx(_fib().ctx)!;
      expect(d.current, isNull);
      expect(d.nowRatio, isNull);
    });

    test('the marker is held between -0.05 and 1.05', () {
      expect(FibChartData.fromCtx(_fib(cur: 250).ctx)!.nowRatio, -0.05);
      expect(FibChartData.fromCtx(_fib(cur: 50).ctx)!.nowRatio, 1.05);
      expect(FibChartData.fromCtx(_fib(cur: 100).ctx)!.nowRatio, 1);
      expect(FibChartData.fromCtx(_fib(cur: 200).ctx)!.nowRatio, 0);
      expect(
        FibChartData.fromCtx(_fib(up: false, cur: 250).ctx)!.nowRatio,
        1.05,
      );
    });

    test('anything else gives no data', () {
      expect(FibChartData.fromCtx(const {}), isNull);
      expect(FibChartData.fromCtx({'fib': 'x'}), isNull);
      expect(
        FibChartData.fromCtx({
          'fib': <Object?>[200.0, 100.0, true],
        }),
        isNull,
      );
      expect(FibChartData.fromCtx(_fibCtx(200, 100, 'up', null)), isNull);
      expect(FibChartData.fromCtx(_fibCtx(100, 200, true, null)), isNull);
      expect(FibChartData.fromCtx(_fibCtx(100, 100, true, null)), isNull);
      expect(FibChartData.fromCtx(_fibCtx(double.nan, 1, true, null)), isNull);
      expect(
        FibChartData.fromCtx(_fibCtx(double.infinity, 1, true, null)),
        isNull,
      );
      expect(FibChartData.fromCtx(_fibCtx(200, 100, true, 'x')), isNull);
      expect(
        FibChartData.fromCtx(_fibCtx(200, 100, true, double.nan)),
        isNull,
      );
      // The range itself overflows.
      expect(FibChartData.fromCtx(_fibCtx(1e308, -1e308, true, null)), isNull);
    });
  });

  group('pivot data (Python draw_pivot)', () {
    test('seven levels in the core order, placed by price', () {
      final d = PivotChartData.fromCtx(_pivot().ctx)!;
      expect(
        [for (final l in d.levels) l.name],
        ['R3', 'R2', 'R1', 'PP', 'S1', 'S2', 'S3'],
      );
      const prices = [
        132.66666666666666,
        121.33333333333333,
        112.66666666666666,
        101.33333333333333,
        92.66666666666666,
        81.33333333333333,
        72.66666666666666,
      ];
      const shares = [
        1.0,
        0.8111111111111112,
        0.6666666666666666,
        0.47777777777777786,
        0.3333333333333333,
        0.14444444444444451,
        0.0,
      ];
      for (var i = 0; i < 7; i++) {
        expect(d.levels[i].price, closeTo(prices[i], 1e-9), reason: '$i');
        expect(d.levels[i].share, closeTo(shares[i], 1e-12), reason: '$i');
      }
      expect([for (final l in d.levels) l.isPivot].indexOf(true), 3);
    });

    test('equal prices: span 1, every level at the bottom (Python)', () {
      final d = PivotChartData.fromCtx({
        'piv': <Object?>[
          <Object?>['R1', 5.0, 'pos'],
          <Object?>['PP', 5.0, 'acc'],
        ],
      })!;
      expect([for (final l in d.levels) l.share], [0, 0]);
    });

    test('anything else gives no data', () {
      expect(PivotChartData.fromCtx(const {}), isNull);
      expect(PivotChartData.fromCtx({'piv': 'x'}), isNull);
      expect(PivotChartData.fromCtx({'piv': <Object?>[]}), isNull);
      expect(
        PivotChartData.fromCtx({
          'piv': <Object?>[
            <Object?>['R1'],
          ],
        }),
        isNull,
      );
      expect(
        PivotChartData.fromCtx({
          'piv': <Object?>[
            <Object?>[1, 5.0, 'pos'],
          ],
        }),
        isNull,
      );
      for (final bad in <Object?>[double.nan, double.infinity, 'x', null]) {
        expect(
          PivotChartData.fromCtx({
            'piv': <Object?>[
              <Object?>['R1', 5.0, 'pos'],
              <Object?>['S1', bad, 'neg'],
            ],
          }),
          isNull,
          reason: '$bad',
        );
      }
    });
  });

  group('label placement', () {
    test('labels with room stay in row 0, centred', () {
      final slots = stackLabels(
        centers: [20, 100, 180],
        widths: [20, 30, 20],
        room: 200,
        gap: 4,
      );
      expect([for (final s in slots) s.row], [0, 0, 0]);
      expect([for (final s in slots) s.left], [10, 85, 170]);
    });

    test('a label that touches the one before goes to the next row', () {
      final slots = stackLabels(
        centers: [50, 60, 120],
        widths: [30, 30, 30],
        room: 300,
        gap: 4,
      );
      expect([for (final s in slots) s.row], [0, 1, 0]);
    });

    test('the gap counts: exactly gap apart is still one row', () {
      final slots = stackLabels(
        centers: [15, 49],
        widths: [30, 30],
        room: 300,
        gap: 4,
      );
      // First ends at 30; second starts at 34.
      expect([for (final s in slots) s.row], [0, 0]);
      final tight = stackLabels(
        centers: [15, 48.9],
        widths: [30, 30],
        room: 300,
        gap: 4,
      );
      expect([for (final s in tight) s.row], [0, 1]);
    });

    test('labels stay inside the room', () {
      final slots = stackLabels(
        centers: [0, 100],
        widths: [20, 20],
        room: 100,
        gap: 4,
      );
      expect([for (final s in slots) s.left], [0, 80]);
      final wide = stackLabels(
        centers: [10],
        widths: [50],
        room: 30,
        gap: 4,
      );
      expect(wide.single.left, 0);
    });

    test('spread: labels with room do not move', () {
      expect(
        spreadLabels([20, 60, 100], height: 10, min: 5, max: 195),
        [20, 60, 100],
      );
    });

    test('spread: equal centres are pushed apart, order kept', () {
      expect(
        spreadLabels([50, 50, 50], height: 10, min: 5, max: 95),
        [50, 60, 70],
      );
      expect(
        spreadLabels([60, 40], height: 30, min: 5, max: 195),
        [70, 40],
      );
    });

    test('spread: stays between min and max', () {
      expect(
        spreadLabels([90, 92, 95], height: 10, min: 5, max: 95),
        [75, 85, 95],
      );
      expect(spreadLabels([0, 0], height: 10, min: 5, max: 95), [5, 15]);
    });
  });

  test('the level charts have their own strings, en and fa', () {
    const en = S(Locale('en'));
    const fa = S(Locale('fa'));
    final persian = RegExp('[\u0600-\u06FF]');
    for (final (a, b) in [
      (en.chartFibTitle, fa.chartFibTitle),
      (en.chartPivotTitle, fa.chartPivotTitle),
      (en.chartOteZone, fa.chartOteZone),
      (en.chartNow, fa.chartNow),
    ]) {
      expect(a, isNotEmpty);
      expect(b, isNot(a));
      expect(persian.hasMatch(b), isTrue, reason: b);
      expect(persian.hasMatch(a), isFalse, reason: a);
    }
    // OTE is Latin: isolated in the Persian text.
    expect(fa.chartOteZone, contains('\u2066OTE\u2069'));
  });

  test('comp, rr, liq, dd, fib and pivot have a chart', () {
    expect(
      {
        for (final e in calcSpecs.entries)
          if (e.value.chart != null) e.key: e.value.chart,
      },
      {
        'comp': CalcChart.curve,
        'rr': CalcChart.rr,
        'liq': CalcChart.liq,
        'dd': CalcChart.dd,
        'fib': CalcChart.fib,
        'pivot': CalcChart.pivot,
      },
    );
  });

  for (final locale in _locales) {
    final tag = locale.languageCode;
    final s = S(locale);

    group('fibonacci chart ($tag)', () {
      testWidgets('empty frame without a result', (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => FibonacciChart(s: s, result: null),
        );
        expect(find.text(s.chartFibTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(find.byKey(LevelChartKeys.fibBar), findsNothing);

        // A result without the chart's numbers is empty too.
        await _pumpChart(
          tester,
          locale,
          (s) => FibonacciChart(s: s, result: _cells(const {})),
        );
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(find.byKey(LevelChartKeys.fibBar), findsNothing);
      });

      testWidgets('bar, OTE zone, ticks and labels, left to right',
          (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => FibonacciChart(s: s, result: _fib()),
        );
        expect(find.text(s.chartEmpty), findsNothing);

        const barWidth = _chartWidth - 2 * 24;
        final bar = _rect(tester, LevelChartKeys.fibBar);
        expect(bar.left, closeTo(24, 0.01));
        expect(bar.width, closeTo(barWidth, 0.01));
        expect(bar.height, Metrics.chartLevelBar);

        // The zone runs from 0.618 to 0.786 of the bar, in every language.
        final ote = _rect(tester, LevelChartKeys.fibOte);
        expect(ote.left, closeTo(24 + barWidth * 0.618, 0.01));
        expect(ote.right, closeTo(24 + barWidth * 0.786, 0.01));
        expect(ote.top, bar.top);
        expect(_plain(s.chartOteZone), findsOneWidget);

        for (final r in fibTicks) {
          final tick = _rect(tester, LevelChartKeys.fibTick(r));
          expect(tick.center.dx, closeTo(24 + barWidth * r, 0.01),
              reason: '$r');
          expect(tick.top, lessThan(bar.top));
          expect(tick.bottom, greaterThan(bar.bottom));
        }
        for (final r in fibTicks) {
          expect(_plain(fmtG(r)), findsOneWidget, reason: 'ratio $r');
        }
        // Prices over the key ticks only (200 up to 100, top to bottom).
        for (final t in ['200', '161.8', '150', '138.2', '121.4', '100']) {
          expect(_plain(t), findsOneWidget, reason: t);
        }
        expect(_plain('176.4'), findsNothing);
        // No current price: no marker.
        expect(find.byKey(LevelChartKeys.fibNow), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the swing captions swap with the direction', (tester) async {
        final high = s.calcText('fib.in.high');
        final low = s.calcText('fib.in.low');
        await _pumpChart(
          tester,
          locale,
          (s) => FibonacciChart(s: s, result: _fib()),
        );
        // Up move: the swing high is ratio 0, at the left. The axis never
        // mirrors, also in Persian.
        expect(
          tester.getRect(_plain(high)).left,
          lessThan(tester.getRect(_plain(low)).left),
        );
        expect(
          tester.getRect(_plain(low)).right,
          closeTo(_chartWidth, 1),
        );

        await _pumpChart(
          tester,
          locale,
          (s) => FibonacciChart(s: s, result: _fib(up: false)),
        );
        expect(
          tester.getRect(_plain(low)).left,
          lessThan(tester.getRect(_plain(high)).left),
        );
        // Down move: ratio 0 is the low, so the prices flip.
        expect(_plain('100'), findsOneWidget);
        expect(_plain('161.8'), findsOneWidget);
        expect(_plain('138.2'), findsOneWidget);
        expect(_plain('200'), findsOneWidget);
      });

      testWidgets('the current price is marked at its ratio', (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => FibonacciChart(s: s, result: _fib(cur: 130)),
        );
        final label = _rect(tester, LevelChartKeys.fibNow);
        expect(_plain('${s.chartNow}  130'), findsOneWidget);
        // 130 on 200 to 100 is ratio 0.7.
        expect(label.center.dx, closeTo(24 + (_chartWidth - 48) * 0.7, 0.5));
        final bar = _rect(tester, LevelChartKeys.fibBar);
        expect(label.top, greaterThan(bar.bottom));

        // Outside the swing: held at 1.05 / -0.05, inside the chart.
        for (final cur in [250.0, 50.0, 1e12, -1e12]) {
          await _pumpChart(
            tester,
            locale,
            (s) => FibonacciChart(s: s, result: _fib(cur: cur)),
          );
          final r = _rect(tester, LevelChartKeys.fibNow);
          expect(r.left, greaterThanOrEqualTo(-0.01), reason: '$cur');
          expect(r.right, lessThanOrEqualTo(_chartWidth + 0.01),
              reason: '$cur');
          expect(tester.takeException(), isNull, reason: '$cur');
        }
      });

      testWidgets('labels never touch each other, at any width',
          (tester) async {
        for (final width in [220.0, 300.0, 312.0, 360.0, 420.0]) {
          for (final result in [
            _fib(cur: 130),
            _fib(high: 123456.789, low: 99999.5, cur: 111111),
            _fib(high: 0.00012345, low: 0.00009876, up: false),
          ]) {
            await _pumpChart(
              tester,
              locale,
              (s) => FibonacciChart(s: s, result: result),
              width: width,
            );
            _expectApart(
              tester,
              [for (final r in fibKeyTicks) LevelChartKeys.fibPrice(r)],
              width,
            );
            _expectApart(
              tester,
              [for (final r in fibTicks) LevelChartKeys.fibRatio(r)],
              width,
            );
            expect(tester.takeException(), isNull, reason: '$width');
          }
        }
      });

      testWidgets('a result that goes away leaves the empty frame',
          (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => FibonacciChart(s: s, result: _fib()),
        );
        expect(find.byKey(LevelChartKeys.fibBar), findsOneWidget);
        await _pumpChart(
          tester,
          locale,
          (s) => FibonacciChart(s: s, result: null),
        );
        expect(find.byKey(LevelChartKeys.fibBar), findsNothing);
        expect(find.text(s.chartEmpty), findsOneWidget);
      });
    });

    group('pivot chart ($tag)', () {
      testWidgets('empty frame without a result', (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => PivotChart(s: s, result: null),
        );
        expect(find.text(s.chartPivotTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(find.byKey(LevelChartKeys.pivotPlot), findsNothing);

        await _pumpChart(
          tester,
          locale,
          (s) => PivotChart(s: s, result: _cells(const {})),
        );
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(find.byKey(LevelChartKeys.pivotPlot), findsNothing);
      });

      testWidgets('levels at their price, name before, price after',
          (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => PivotChart(s: s, result: _pivot()),
        );
        expect(find.text(s.chartEmpty), findsNothing);
        final plot = _rect(tester, LevelChartKeys.pivotPlot);
        expect(plot.height, Metrics.chartHeight);

        // Python: y0 = 16, y1 = h - 16, y = y0 + (y1 - y0) * (1 - share).
        const shares = {
          'R3': 1.0,
          'R2': 0.8111111111111112,
          'R1': 0.6666666666666666,
          'PP': 0.47777777777777786,
          'S1': 0.3333333333333333,
          'S2': 0.14444444444444451,
          'S3': 0.0,
        };
        const prices = {
          'R3': '132.6667',
          'R2': '121.3333',
          'R1': '112.6667',
          'PP': '101.3333',
          'S1': '92.6667',
          'S2': '81.3333',
          'S3': '72.6667',
        };
        var lastY = -1.0;
        shares.forEach((name, share) {
          final line = _rect(tester, LevelChartKeys.pivotLine(name));
          final expected =
              plot.top + 16 + (Metrics.chartHeight - 32) * (1 - share);
          expect(line.center.dy, closeTo(expected, 0.01), reason: name);
          expect(line.center.dy, greaterThan(lastY), reason: name);
          lastY = line.center.dy;
          // PP is the heavy line.
          expect(
            line.height,
            name == 'PP' ? Metrics.rule : Metrics.hairline,
            reason: name,
          );

          final nameBox = _rect(tester, LevelChartKeys.pivotName(name));
          final priceBox = _rect(tester, LevelChartKeys.pivotPrice(name));
          expect(nameBox.right, lessThanOrEqualTo(line.left + 0.01));
          expect(priceBox.left, greaterThanOrEqualTo(line.right - 0.01));
          expect(priceBox.right, lessThanOrEqualTo(_chartWidth + 0.01));
          // Names and prices sit on their line (no overlap, so no spread).
          expect(priceBox.center.dy, closeTo(line.center.dy, 0.5));
          expect(_plain(name), findsOneWidget, reason: name);
          expect(_plain(prices[name]!), findsOneWidget, reason: name);
        });
        expect(tester.takeException(), isNull);
      });

      testWidgets('every method gives seven levels', (tester) async {
        for (final m in ['Classic', 'Fibonacci', 'Camarilla', 'Woodie']) {
          await _pumpChart(
            tester,
            locale,
            (s) => PivotChart(s: s, result: _pivot(method: m)),
          );
          for (final n in ['R3', 'R2', 'R1', 'PP', 'S1', 'S2', 'S3']) {
            expect(
              find.byKey(LevelChartKeys.pivotLine(n)),
              findsOneWidget,
              reason: '$m $n',
            );
          }
          expect(tester.takeException(), isNull, reason: m);
        }
      });

      testWidgets('levels that are almost the same price keep apart',
          (tester) async {
        // PP 0.1 above R1: the lines are about 0.1 px apart.
        final ctx = {
          'piv': <Object?>[
            <Object?>['R3', 200.0, 'pos'],
            <Object?>['R2', 150.0, 'pos'],
            <Object?>['R1', 100.0, 'pos'],
            <Object?>['PP', 100.1, 'acc'],
            <Object?>['S1', 50.0, 'neg'],
            <Object?>['S2', 25.0, 'neg'],
            <Object?>['S3', 0.0, 'neg'],
          ],
        };
        await _pumpChart(
          tester,
          locale,
          (s) => PivotChart(s: s, result: _cells(ctx)),
        );
        final plot = _rect(tester, LevelChartKeys.pivotPlot);
        const names = ['R3', 'R2', 'R1', 'PP', 'S1', 'S2', 'S3'];
        final rects = [
          for (final n in names) _rect(tester, LevelChartKeys.pivotName(n)),
        ];
        for (var i = 0; i < rects.length; i++) {
          expect(rects[i].top, greaterThanOrEqualTo(plot.top - 0.01));
          expect(rects[i].bottom, lessThanOrEqualTo(plot.bottom + 0.01));
          for (var j = i + 1; j < rects.length; j++) {
            expect(rects[i].deflate(0.01).overlaps(rects[j].deflate(0.01)),
                isFalse,
                reason: '$i $j');
          }
        }
        // The lines themselves stay at their price.
        final r1 = _rect(tester, LevelChartKeys.pivotLine('R1')).center.dy;
        final pp = _rect(tester, LevelChartKeys.pivotLine('PP')).center.dy;
        expect(r1 - pp, closeTo(0.084, 0.01));
        expect(tester.takeException(), isNull);
      });

      testWidgets('narrow and wide charts keep every text inside',
          (tester) async {
        for (final width in [160.0, 240.0, 312.0, 420.0]) {
          await _pumpChart(
            tester,
            locale,
            (s) => PivotChart(s: s, result: _pivot()),
            width: width,
          );
          for (final n in ['R3', 'PP', 'S3']) {
            expect(
              _rect(tester, LevelChartKeys.pivotPrice(n)).right,
              lessThanOrEqualTo(width + 0.01),
              reason: '$n at $width',
            );
          }
          expect(tester.takeException(), isNull, reason: '$width');
        }
      });
    });

    group('on the calculator screens ($tag)', () {
      testWidgets('fib: empty frame, then the bar, then the marker',
          (tester) async {
        await _pumpScreen(tester, locale, 'fib');
        expect(find.text(s.chartFibTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(find.byKey(LevelChartKeys.fibBar), findsNothing);

        await _type(tester, 'high', '200');
        await _type(tester, 'low', '100');
        expect(find.text(s.chartEmpty), findsNothing);
        expect(find.byKey(LevelChartKeys.fibBar), findsOneWidget);
        expect(find.byKey(LevelChartKeys.fibNow), findsNothing);

        await _type(tester, 'cur', '130');
        expect(find.byKey(LevelChartKeys.fibNow), findsOneWidget);
        expect(_plain('${s.chartNow}  130'), findsOneWidget);

        // Down move: the bar starts at the low.
        Finder end(String key) =>
            _inPlot(LevelChartKeys.fibPlot, s.calcText(key));
        await tester.tap(find.text(s.calcText('choice.down')));
        await tester.pump();
        expect(
          tester.getRect(end('fib.in.low')).left,
          lessThan(tester.getRect(end('fib.in.high')).left),
        );

        // An invalid swing blanks the chart (no stale numbers).
        await _type(tester, 'high', '100');
        expect(find.byKey(LevelChartKeys.fibBar), findsNothing);
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('pivot: empty frame, then the ladder follows the method',
          (tester) async {
        await _pumpScreen(tester, locale, 'pivot');
        expect(find.text(s.chartPivotTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);

        await _type(tester, 'high', '110');
        await _type(tester, 'low', '90');
        await _type(tester, 'close', '104');
        expect(find.text(s.chartEmpty), findsNothing);
        expect(find.byKey(LevelChartKeys.pivotPlot), findsOneWidget);
        expect(_inPlot(LevelChartKeys.pivotPlot, '101.3333'), findsOneWidget);

        await tester.tap(find.descendant(
          of: find.byKey(CalculatorScreen.inputKey('method')),
          matching: find.text(s.calcText('pivot.method.woodie')),
        ));
        await tester.pump();
        expect(_inPlot(LevelChartKeys.pivotPlot, '102'), findsOneWidget);
        expect(_inPlot(LevelChartKeys.pivotPlot, '101.3333'), findsNothing);

        await _type(tester, 'close', '');
        expect(find.byKey(LevelChartKeys.pivotPlot), findsNothing);
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('three columns at 1280, the chart under the results at 840',
          (tester) async {
        for (final id in ['fib', 'pivot']) {
          await _pumpScreen(tester, locale, id);
          final title = id == 'fib' ? s.chartFibTitle : s.chartPivotTitle;
          final wide = tester.getRect(find.text(title));
          final results = tester.getRect(
            find.byKey(CalculatorScreen.rowKey(0)),
          );
          // The panes mirror in Persian: the chart is left of the results.
          if (locale.languageCode == 'fa') {
            expect(wide.right, lessThan(results.left + 0.01), reason: id);
          } else {
            expect(wide.left, greaterThan(results.right - 0.01), reason: id);
          }

          await _pumpScreen(tester, locale, id, width: 840);
          final narrow = tester.getRect(find.text(title));
          final last = tester.getRect(
            find.byKey(CalculatorScreen.rowKey(id == 'fib' ? 11 : 7)),
          );
          expect(narrow.top, greaterThan(last.bottom - 0.01), reason: id);
          expect(tester.takeException(), isNull, reason: id);
        }
      });
    });
  }
}
