import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calc_spec.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/calculators/risk_chart_data.dart';
import 'package:trader_calc_app/features/calculators/risk_charts.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_core/trader_core.dart';

const _locales = [Locale('en'), Locale('fa')];

/// The true minus the charts show instead of a hyphen.
const _minus = '\u2212';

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

Map<String, Object?> _rr(double rr, [List<double>? prices]) => {
      'rr': rr,
      'rrp': prices ?? <double>[95, 100, 110],
    };

Map<String, Object?> _liq({
  num d = 1,
  double en = 100,
  double lev = 7,
  double mmr = 0.5,
}) =>
    {
      'liq': <String, Object?>{'d': d, 'en': en, 'lev': lev, 'mmr': mmr},
    };

/// The Text whose text is exactly [text] (Text.rich included).
Finder _plain(String text) => find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? w.textSpan?.toPlainText()) == text,
      description: 'Text "$text"',
    );

Finder _row(int i) => find.byKey(RiskChartKeys.row(i));

/// Length of the bar of row [i]: the second Container (the first is the axis).
double _barWidth(WidgetTester tester, int i) => tester
    .getSize(
      find.descendant(of: _row(i), matching: find.byType(Container)).at(1),
    )
    .width;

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
      // The screen's contract: a key that contains the id, else a re-pump
      // with another id keeps the first calculator's state (spec, controllers).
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
  // Expected numbers come from the Python formulas of `draw_rr`, `draw_dd`
  // and `draw_liq` run on the reference's own `c_rr`, `c_dd` and `c_liq`.
  group('rr data (Python draw_rr)', () {
    test('the entry splits the bar at 1 / (1 + rr)', () {
      final d = RrBarData.fromCtx(_rr(2))!;
      expect(d.rr, 2);
      expect([d.stop, d.entry, d.target], [95, 100, 110]);
      expect(d.riskShare, closeTo(1 / 3, 1e-12));
    });

    test('an infinite ratio puts the entry at the left end', () {
      final d = RrBarData.fromCtx(_rr(double.infinity))!;
      expect(d.riskShare, 0);
    });

    test('anything else gives no data', () {
      expect(RrBarData.fromCtx(const {}), isNull);
      expect(
          RrBarData.fromCtx({
            'rr': 'x',
            'rrp': <double>[1, 2, 3]
          }),
          isNull);
      expect(
          RrBarData.fromCtx({
            'rr': 2.0,
            'rrp': <double>[1, 2]
          }),
          isNull);
      expect(RrBarData.fromCtx({'rr': 2.0}), isNull);
      expect(RrBarData.fromCtx(_rr(double.nan)), isNull);
      expect(RrBarData.fromCtx(_rr(-1)), isNull);
      expect(RrBarData.fromCtx(_rr(2, [1, double.nan, 3])), isNull);
      expect(RrBarData.fromCtx(_rr(2, [1, 2, double.infinity])), isNull);
    });
  });

  group('dd data (Python draw_dd)', () {
    test('without a result: the nine references', () {
      final rows = ddRows(const {});
      expect(rows.length, 9);
      expect([for (final r in rows) r.drawdown], ddReferences);
      expect(rows.any((r) => r.you), isFalse);
      expect(rows.first.gain, closeTo(11.11111111111111, 1e-9));
      expect(rows.first.share, closeTo(0.1111111111111111, 1e-12));
      expect(rows[1].gain, closeTo(25, 1e-9));
      expect(rows[1].share, closeTo(1 / 6, 1e-12));
      expect(rows.last.gain, closeTo(900, 1e-9));
      expect(rows.last.share, closeTo(1, 1e-12));
    });

    test('the own drawdown is the first row', () {
      final rows = ddRows({'dd': 25.0});
      expect(rows.length, 10);
      expect(rows.first.you, isTrue);
      expect(rows.first.drawdown, 25);
      expect(rows.first.gain, closeTo(33.33333333333333, 1e-9));
      expect(rows.first.share, closeTo(0.19245008972987523, 1e-12));
      expect(rows.skip(1).every((r) => !r.you), isTrue);
      expect(ddRows({'dd': 30})[0].share, closeTo(0.2182178902359924, 1e-12));
    });

    test('above 90% the scale grows so every bar fits', () {
      final rows = ddRows({'dd': 99.0});
      expect(rows.first.gain, closeTo(9900, 1e-6));
      expect(rows.first.share, closeTo(1, 1e-12));
      expect(rows.last.share, closeTo(0.30151134457776363, 1e-12));
    });

    test('not finite or out of range: no own row, no exception', () {
      for (final dd in <Object?>[
        double.nan,
        double.infinity,
        double.negativeInfinity,
        0,
        -5.0,
        100.0,
        250.0,
        'x',
        null,
      ]) {
        final rows = ddRows({'dd': dd});
        expect(rows.length, 9, reason: '$dd');
        expect(rows.every((r) => r.share.isFinite), isTrue, reason: '$dd');
      }
    });
  });

  group('liq data (Python draw_liq)', () {
    test('references plus the own leverage, ascending', () {
      final rows = liqRows(_liq());
      expect(
        [for (final r in rows) r.leverage],
        [2, 3, 5, 7, 10, 20, 25, 50, 100],
      );
      expect([for (final r in rows) r.you].indexOf(true), 3);
      expect(rows.where((r) => r.you).length, 1);
      expect(rows[0].distance, closeTo(49.5, 1e-9));
      expect(rows[0].price, closeTo(50.5, 1e-9));
      expect(rows[0].share, closeTo(1, 1e-12));
      expect(rows[1].distance, closeTo(32.83333333333333, 1e-9));
      expect(rows[1].price, closeTo(67.16666666666666, 1e-9));
      expect(rows[1].share, closeTo(0.8144321109212623, 1e-12));
      expect(rows[3].distance, closeTo(13.785714285714285, 1e-9));
      expect(rows[3].price, closeTo(86.21428571428571, 1e-9));
      expect(rows[3].share, closeTo(0.5277303084903107, 1e-12));
      expect(rows[8].share, closeTo(0.10050378152592122, 1e-12));
    });

    test('an own leverage that is a reference gives no extra row', () {
      final rows = liqRows(_liq(lev: 10, mmr: 1, d: -1));
      expect(rows.length, 8);
      expect(rows[3].leverage, 10);
      expect(rows[3].you, isTrue);
      expect(rows[3].price, closeTo(109, 1e-9));
      expect(rows[3].share, closeTo(0.42857142857142866, 1e-12));
      // 100x with mmr 1%: nothing left of the margin, a distance of zero.
      expect(rows.last.distance, closeTo(0, 1e-12));
      expect(rows.last.share, closeTo(0, 1e-12));
    });

    test('1x with no maintenance margin reaches zero', () {
      final rows = liqRows(_liq(lev: 1, mmr: 0));
      expect(rows.first.leverage, 1);
      expect(rows.first.you, isTrue);
      expect(rows.first.distance, closeTo(100, 1e-9));
      expect(rows.first.price, closeTo(0, 1e-9));
      expect(rows.first.share, closeTo(1, 1e-12));
      expect(rows[1].share, closeTo(0.7071067811865476, 1e-12));
    });

    test('anything else gives no rows', () {
      expect(liqRows(const {}), isEmpty);
      expect(liqRows({'liq': 'x'}), isEmpty);
      expect(liqRows(_liq(lev: double.nan)), isEmpty);
      expect(liqRows(_liq(lev: double.infinity)), isEmpty);
      expect(liqRows(_liq(lev: 0.5)), isEmpty);
      expect(liqRows(_liq(en: double.infinity)), isEmpty);
      expect(liqRows(_liq(mmr: double.nan)), isEmpty);
      expect(liqRows(_liq(d: double.nan)), isEmpty);
      expect(
        liqRows({
          'liq': <String, Object?>{'d': 1, 'en': 100.0, 'lev': 5.0},
        }),
        isEmpty,
      );
    });

    test('a maintenance margin at or above every 1 / lev: bars of zero', () {
      final rows = liqRows(_liq(lev: 1, mmr: 100));
      expect(rows.every((r) => r.share == 0), isTrue);
      expect(rows.every((r) => r.distance == 0), isTrue);
    });
  });

  group('strings', () {
    test('en and fa exist, differ, and fa is Persian script', () {
      const en = S(Locale('en'));
      const fa = S(Locale('fa'));
      final persian = RegExp('[\u0600-\u06FF]');
      for (final (a, b) in [
        (en.chartRrTitle, fa.chartRrTitle),
        (en.chartDdTitle, fa.chartDdTitle),
        (en.chartLiqTitle, fa.chartLiqTitle),
        (en.chartStop, fa.chartStop),
        (en.chartEntry, fa.chartEntry),
        (en.chartTarget, fa.chartTarget),
        (en.chartYou, fa.chartYou),
      ]) {
        expect(a, isNotEmpty);
        expect(b, isNot(a));
        expect(persian.hasMatch(b), isTrue, reason: b);
        expect(persian.hasMatch(a), isFalse, reason: a);
      }
      expect(en.chartRewardR('2.50'), '2.50R');
      expect(fa.chartOneR, '1R');
    });
  });

  test('rr, liq and dd have their chart (fib and pivot: level_charts_test)',
      () {
    expect(
      {
        for (final e in calcSpecs.entries)
          if (e.value.chart != null) e.key: e.value.chart,
      },
      containsPair('rr', CalcChart.rr),
    );
    expect(calcSpecs['liq']!.chart, CalcChart.liq);
    expect(calcSpecs['dd']!.chart, CalcChart.dd);
    expect(calcSpecs['comp']!.chart, CalcChart.curve);
  });

  for (final locale in _locales) {
    final tag = locale.languageCode;
    final s = S(locale);

    group('risk / reward chart ($tag)', () {
      testWidgets('empty frame without a result', (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => RiskRewardChart(s: s, result: null),
        );
        expect(find.text(s.chartRrTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(find.byKey(RiskChartKeys.rrBar), findsNothing);

        // A result without the chart's numbers is empty too.
        await _pumpChart(
          tester,
          locale,
          (s) => RiskRewardChart(s: s, result: _cells(const {})),
        );
        expect(find.text(s.chartEmpty), findsOneWidget);
      });

      testWidgets('bar split 1 : rr, names and prices, left to right',
          (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => RiskRewardChart(s: s, result: _cells(_rr(2))),
        );
        expect(find.text(s.chartEmpty), findsNothing);
        final risk = tester.getRect(find.byKey(RiskChartKeys.rrRisk));
        final reward = tester.getRect(find.byKey(RiskChartKeys.rrReward));
        expect(risk.width, closeTo(_chartWidth / 3, 0.01));
        expect(reward.width, closeTo(_chartWidth * 2 / 3, 0.01));
        // The axis never mirrors: risk on the left in Persian too.
        expect(risk.right, closeTo(reward.left, 0.01));
        expect(risk.left, lessThan(reward.left));

        expect(find.text('1R'), findsOneWidget);
        expect(find.text('2.00R'), findsOneWidget);
        expect(_plain('${s.chartEntry}  100'), findsOneWidget);
        expect(_plain('${s.chartStop}  95'), findsOneWidget);
        expect(_plain('${s.chartTarget}  110'), findsOneWidget);

        // The entry label is centred on the split.
        final entry = tester.getRect(find.byKey(RiskChartKeys.rrEntry));
        expect(entry.center.dx, closeTo(risk.right, 0.5));
        expect(tester.takeException(), isNull);
      });

      testWidgets('a result that goes away leaves the empty frame',
          (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => RiskRewardChart(s: s, result: _cells(_rr(2))),
        );
        expect(find.byKey(RiskChartKeys.rrBar), findsOneWidget);
        await _pumpChart(
          tester,
          locale,
          (s) => RiskRewardChart(s: s, result: null),
        );
        expect(find.byKey(RiskChartKeys.rrBar), findsNothing);
        expect(find.text(s.chartEmpty), findsOneWidget);
      });

      testWidgets('extreme ratios keep every label inside the bar',
          (tester) async {
        for (final rr in [1e-9, 1e9, double.infinity]) {
          await _pumpChart(
            tester,
            locale,
            (s) => RiskRewardChart(
              s: s,
              result: _cells(_rr(rr, [99.99, 100, 1e300])),
            ),
          );
          final entry = tester.getRect(find.byKey(RiskChartKeys.rrEntry));
          expect(entry.left, greaterThanOrEqualTo(0), reason: '$rr');
          expect(
            entry.right,
            lessThanOrEqualTo(_chartWidth + 0.01),
            reason: '$rr',
          );
          expect(tester.takeException(), isNull, reason: '$rr');
        }
        // A side too narrow for its text shows no text; the other keeps it.
        await _pumpChart(
          tester,
          locale,
          (s) => RiskRewardChart(s: s, result: _cells(_rr(1e9))),
        );
        expect(find.text('1R'), findsNothing);
        await _pumpChart(
          tester,
          locale,
          (s) => RiskRewardChart(s: s, result: _cells(_rr(1e-9))),
        );
        expect(find.text('1R'), findsOneWidget);
      });

      testWidgets('not finite numbers: empty frame, no exception',
          (tester) async {
        for (final ctx in [
          _rr(double.nan),
          _rr(2, [double.nan, 100, 110]),
          _rr(2, [95, double.infinity, 110]),
        ]) {
          await _pumpChart(
            tester,
            locale,
            (s) => RiskRewardChart(s: s, result: _cells(ctx)),
          );
          expect(find.text(s.chartEmpty), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        // An infinite ratio is drawn: all reward, the text says so.
        await _pumpChart(
          tester,
          locale,
          (s) => RiskRewardChart(s: s, result: _cells(_rr(double.infinity))),
        );
        expect(find.byKey(RiskChartKeys.rrBar), findsOneWidget);
        expect(find.text('infR'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('narrow and wide', (tester) async {
        for (final width in [140.0, 200.0, 300.0, 600.0]) {
          await _pumpChart(
            tester,
            locale,
            (s) => RiskRewardChart(
              s: s,
              result: _cells(_rr(2.5, [1234.5678, 1500.12, 2000])),
            ),
            width: width,
          );
          expect(tester.takeException(), isNull, reason: '$width');
        }
      });
    });

    group('drawdown chart ($tag)', () {
      testWidgets('without a result the references stay (Python)',
          (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => DrawdownChart(s: s, result: null),
        );
        expect(find.text(s.chartDdTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsNothing);
        expect(_row(8), findsOneWidget);
        expect(_row(9), findsNothing);
        expect(find.text('${_minus}10%'), findsOneWidget);
        expect(find.text('+11%'), findsOneWidget);
        expect(find.text('${_minus}90%'), findsOneWidget);
        expect(find.text('+900%'), findsOneWidget);
        expect(find.text(s.chartYou), findsNothing);
        // Bars grow with the square root of the gain: 20% is 1.5 times 10%.
        expect(_barWidth(tester, 1) / _barWidth(tester, 0), closeTo(1.5, 1e-6));
        expect(tester.takeException(), isNull);
      });

      testWidgets('the own drawdown is the first row', (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => DrawdownChart(s: s, result: _cells({'dd': 25.0})),
        );
        expect(_row(9), findsOneWidget);
        expect(_row(10), findsNothing);
        expect(find.text(s.chartYou), findsOneWidget);
        expect(find.text('${_minus}25%'), findsOneWidget);
        expect(find.text('+33%'), findsOneWidget);
        // The row sits above the references and is left to right.
        final you = tester.getRect(_row(0));
        expect(you.top, lessThan(tester.getRect(_row(1)).top));
        expect(
          tester.getTopLeft(find.text(s.chartYou)).dx,
          lessThan(tester.getTopLeft(find.text('${_minus}25%')).dx),
        );
        // share 0.19245 against 0.11111 for the 10% reference.
        expect(
          _barWidth(tester, 0) / _barWidth(tester, 1),
          closeTo(0.19245008972987523 / 0.1111111111111111, 1e-6),
        );
      });

      testWidgets('not finite: references only, no exception', (tester) async {
        for (final dd in [double.nan, double.infinity, 100.0]) {
          await _pumpChart(
            tester,
            locale,
            (s) => DrawdownChart(s: s, result: _cells({'dd': dd})),
          );
          expect(_row(8), findsOneWidget, reason: '$dd');
          expect(_row(9), findsNothing, reason: '$dd');
          expect(tester.takeException(), isNull, reason: '$dd');
        }
      });

      testWidgets('narrow width and a drawdown near 100%', (tester) async {
        for (final width in [140.0, 240.0, 360.0]) {
          await _pumpChart(
            tester,
            locale,
            (s) => DrawdownChart(s: s, result: _cells({'dd': 99.99})),
            width: width,
          );
          expect(tester.takeException(), isNull, reason: '$width');
        }
      });
    });

    group('liquidation chart ($tag)', () {
      testWidgets('empty frame without a result', (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => LiquidationChart(s: s, result: null),
        );
        expect(find.text(s.chartLiqTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(find.byKey(RiskChartKeys.bars), findsNothing);
      });

      testWidgets('one row per leverage, the own one included', (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => LiquidationChart(s: s, result: _cells(_liq())),
        );
        expect(find.text(s.chartEmpty), findsNothing);
        expect(_row(8), findsOneWidget);
        expect(_row(9), findsNothing);
        expect(find.text('2x'), findsOneWidget);
        expect(find.text('7x'), findsOneWidget);
        expect(find.text('100x'), findsOneWidget);
        expect(find.text('${_minus}49.50%  @ 50.5'), findsOneWidget);
        expect(find.text('${_minus}13.79%  @ 86.2143'), findsOneWidget);
        expect(find.text('${_minus}0.50%  @ 99.5'), findsOneWidget);
        // Rows run from low to high leverage, the 7x one is the fourth.
        expect(
          tester.getTopLeft(find.text('7x')).dy,
          greaterThan(tester.getTopLeft(find.text('5x')).dy),
        );
        expect(
          tester.getTopLeft(find.text('7x')).dy,
          lessThan(tester.getTopLeft(find.text('10x')).dy),
        );
        // The 2x bar is the longest (share 1), 3x is 0.8144 of it.
        expect(
          _barWidth(tester, 1) / _barWidth(tester, 0),
          closeTo(0.8144321109212623, 1e-6),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('short: liquidation above the entry', (tester) async {
        await _pumpChart(
          tester,
          locale,
          (s) => LiquidationChart(
            s: s,
            result: _cells(_liq(d: -1, lev: 10, mmr: 1)),
          ),
        );
        expect(_row(7), findsOneWidget);
        expect(_row(8), findsNothing);
        expect(find.text('${_minus}49.00%  @ 149'), findsOneWidget);
        expect(find.text('${_minus}9.00%  @ 109'), findsOneWidget);
        // Zero distance has no sign.
        expect(find.text('0.00%  @ 100'), findsOneWidget);
      });

      testWidgets('not finite numbers: empty frame, no exception',
          (tester) async {
        for (final ctx in [
          _liq(lev: double.nan),
          _liq(en: double.infinity),
          _liq(mmr: double.nan),
          _liq(lev: double.infinity),
          const <String, Object?>{'liq': 'x'},
        ]) {
          await _pumpChart(
            tester,
            locale,
            (s) => LiquidationChart(s: s, result: _cells(ctx)),
          );
          expect(find.text(s.chartEmpty), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        // A price that overflows is shown as inf.
        await _pumpChart(
          tester,
          locale,
          (s) => LiquidationChart(
            s: s,
            result: _cells(_liq(d: -1, en: 1.7e308, lev: 2)),
          ),
        );
        expect(find.textContaining('@ inf'), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('narrow widths do not throw', (tester) async {
        for (final width in [140.0, 240.0, 600.0]) {
          await _pumpChart(
            tester,
            locale,
            (s) => LiquidationChart(
              s: s,
              result: _cells(_liq(en: 1234567.89, lev: 125)),
            ),
            width: width,
          );
          expect(tester.takeException(), isNull, reason: '$width');
        }
      });
    });

    group('on the calculator screens ($tag)', () {
      testWidgets('rr: empty, then the bar, then empty again', (tester) async {
        await _pumpScreen(tester, locale, 'rr');
        expect(find.text(s.chartRrTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);

        await _type(tester, 'entry', '100');
        await _type(tester, 'sl', '95');
        await _type(tester, 'tp', '110');
        expect(find.text(s.chartEmpty), findsNothing);
        expect(find.byKey(RiskChartKeys.rrBar), findsOneWidget);
        expect(find.text('2.00R'), findsOneWidget);

        // The core refuses a target on the wrong side: no stale bar.
        await _type(tester, 'tp', '90');
        expect(find.byKey(RiskChartKeys.rrBar), findsNothing);
        expect(find.text(s.chartEmpty), findsOneWidget);
      });

      testWidgets('liq: rows follow the inputs', (tester) async {
        await _pumpScreen(tester, locale, 'liq');
        expect(find.text(s.chartLiqTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);

        await _type(tester, 'entry', '100');
        await _type(tester, 'lev', '7');
        await _type(tester, 'mmr', '0.5');
        expect(find.text(s.chartEmpty), findsNothing);
        expect(find.text('7x'), findsOneWidget);
        expect(find.text('${_minus}13.79%  @ 86.2143'), findsOneWidget);

        await _type(tester, 'lev', '0');
        expect(find.byKey(RiskChartKeys.bars), findsNothing);
        expect(find.text(s.chartEmpty), findsOneWidget);
      });

      testWidgets('dd: references first, the own row once there is a result',
          (tester) async {
        await _pumpScreen(tester, locale, 'dd');
        expect(find.text(s.chartDdTitle), findsOneWidget);
        expect(_row(8), findsOneWidget);
        expect(_row(9), findsNothing);

        await _type(tester, 'dd', '25');
        expect(_row(9), findsOneWidget);
        expect(find.text(s.chartYou), findsOneWidget);

        await _type(tester, 'dd', '150');
        expect(_row(9), findsNothing);
        expect(_row(8), findsOneWidget);
      });

      testWidgets('third column when wide, else under the results',
          (tester) async {
        for (final id in ['rr', 'liq', 'dd']) {
          // Output 3 is a result row on all three screens (no hero there).
          Rect row() => tester.getRect(find.byKey(CalculatorScreen.rowKey(3)));
          Rect title() => tester.getRect(
                find.text(switch (id) {
                  'rr' => s.chartRrTitle,
                  'liq' => s.chartLiqTitle,
                  _ => s.chartDdTitle,
                }),
              );

          await _pumpScreen(tester, locale, id);
          // The column order mirrors in RTL; the bars inside do not.
          if (tag == 'fa') {
            expect(title().right, lessThan(row().left), reason: id);
          } else {
            expect(title().left, greaterThan(row().right), reason: id);
          }

          await _pumpScreen(tester, locale, id, width: 840);
          expect(title().top, greaterThan(row().bottom), reason: id);

          await _pumpScreen(tester, locale, id, width: 360);
          expect(title().top, greaterThan(row().bottom), reason: id);
          expect(tester.takeException(), isNull, reason: id);
        }
      });
    });
  }
}
