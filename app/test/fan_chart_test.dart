import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calc_evaluation.dart';
import 'package:trader_calc_app/features/calculators/calc_providers.dart';
import 'package:trader_calc_app/features/calculators/calc_runner.dart';
import 'package:trader_calc_app/features/calculators/calc_spec.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/calculators/fan_chart_data.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/widgets/widgets.dart';
import 'package:trader_core/trader_core.dart';

const _locales = [Locale('en'), Locale('fa')];
const _en = S(Locale('en'));
const _fa = S(Locale('fa'));

/// Golden mc_full case 1.
const _values = <String, Object?>{
  'start': 10000.0,
  'wr': 45.0,
  'rr': 2.0,
  'risk': 1.0,
  'n': 100.0,
  'sims': 100.0,
  'dd': 20.0,
  'seed': 7.0,
};

CalcCells _golden() => runMonteCarlo(_values, const Settings()) as CalcCells;

Map<String, Object?> _ctx({
  Object? idxs = const [0, 1],
  Object? start = 100.0,
  Object? p95 = const [100.0, 120.0],
}) =>
    {
      'mc': {
        'idxs': idxs,
        'start': start,
        'bands': {
          '5': const [100.0, 90.0],
          '25': const [100.0, 95.0],
          '50': const [100.0, 105.0],
          '75': const [100.0, 110.0],
          '95': p95,
        },
      },
    };

/// Stands in for the isolate: a call waits until the test releases it.
class _ManualRunner {
  final List<Map<String, Object?>> calls = [];
  final List<Completer<CalcOutcome>> _waiting = [];

  Future<CalcOutcome> call(
    String id,
    Map<String, Object?> values,
    Settings settings,
  ) {
    calls.add(values);
    final c = Completer<CalcOutcome>();
    _waiting.add(c);
    return c.future;
  }

  void release() => _waiting.last
      .complete(runCalcById(monteCarloId, calls.last, const Settings()));
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Locale locale,
  _ManualRunner runner, {
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final theme = buildTheme(Brightness.dark, locale)
      .copyWith(platform: TargetPlatform.linux);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localeProvider.overrideWith((ref) => locale),
        calcRunnerProvider.overrideWithValue(runner.call),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: _locales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: theme,
        darkTheme: theme,
        home: const Scaffold(body: CalculatorScreen(id: monteCarloId)),
      ),
    ),
  );
  // Never settles while a run is on its way: the loading line moves.
  await tester.pump();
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

Finder get _plot => find.byKey(ChartFrame.plotKey);
Finder get _readout => find.byKey(ChartFrame.readoutKey);
Finder _inChart(String text) => find.descendant(
      of: find.byType(ChartFrame),
      matching: find.text(text),
    );

void main() {
  test('the simulator has the fan chart', () {
    expect(mcSpec.chart, CalcChart.fan);
  });

  group('FanChartData', () {
    test('golden case 1: ordered bands that end at the result cells', () {
      final cells = _golden();
      final d = FanChartData.fromCtx(cells.ctx)!;
      expect(d.start, 10000);
      expect(d.idxs.first, 0);
      expect(d.idxs.last, 100);
      for (final band in [d.p5, d.p25, d.p50, d.p75, d.p95]) {
        expect(band, hasLength(d.idxs.length));
        expect(band.first, 10000);
      }
      for (var i = 0; i < d.idxs.length; i++) {
        expect(d.p5[i], lessThanOrEqualTo(d.p25[i]));
        expect(d.p25[i], lessThanOrEqualTo(d.p50[i]));
        expect(d.p50[i], lessThanOrEqualTo(d.p75[i]));
        expect(d.p75[i], lessThanOrEqualTo(d.p95[i]));
      }
      expect(fmtMoney(d.p50.last), cells.cells[0].text);
      expect(fmtMoney(d.p5.last), cells.cells[1].text);
      expect(fmtMoney(d.p95.last), cells.cells[2].text);
    });

    test('missing or broken numbers give no data', () {
      expect(FanChartData.fromCtx(_ctx()), isNotNull);
      expect(FanChartData.fromCtx(const {}), isNull);
      expect(FanChartData.fromCtx(_ctx(idxs: const [0])), isNull);
      expect(FanChartData.fromCtx(_ctx(idxs: const [0, 1, 2])), isNull);
      expect(FanChartData.fromCtx(_ctx(start: null)), isNull);
      expect(FanChartData.fromCtx(_ctx(p95: null)), isNull);
      expect(
        FanChartData.fromCtx(_ctx(p95: const [100.0, double.infinity])),
        isNull,
      );
    });
  });

  test('end labels never overlap and stay inside the chart', () {
    (double, double, double) at(double a, double b, double c) =>
        ChartScale.endLabelCenters(a, b, c, height: 16, chartHeight: 200);
    expect(at(30, 100, 160), (30, 100, 160));
    expect(at(98, 100, 102), (84, 100, 116));
    expect(at(10, 12, 14), (8, 24, 40));
    expect(at(196, 198, 199), (160, 176, 192));
  });

  test('a wider right margin narrows the plot', () {
    final scale = ChartScale(
      size: const Size(390, 200),
      min: 0,
      max: 1,
      count: 2,
      right: 40,
    );
    expect(scale.x(1), 350);
  });

  test('strings exist in en and fa; numbers in fa are isolated', () {
    expect(_en.chartTrade(0), 'Trade 0');
    expect(
      _en.chartFanReadout(5, '1.00', '0.50', '2.00'),
      'Trade 5:  median 1.00\n5-95%:  0.50  to  2.00',
    );
    expect(_fa.chartFanTitle, isNot(_en.chartFanTitle));
    expect(_fa.chartTrade(5), contains('\u20665\u2069'));
    final fa = _fa.chartFanReadout(5, '1.00', '0.50', '2.00');
    for (final n in ['1.00', '0.50', '2.00', '5-95%']) {
      expect(fa, contains('\u2066$n\u2069'));
    }
  });

  for (final locale in _locales) {
    final tag = locale.languageCode;
    final s = S(locale);

    testWidgets('$tag: dash while loading, then bands and median',
        (tester) async {
      final runner = _ManualRunner();
      await _pumpScreen(tester, locale, runner);
      expect(find.text(s.chartFanTitle), findsOneWidget);
      expect(_inChart(emptyDash), findsOneWidget);
      expect(_inChart(s.chartEmpty), findsNothing);
      expect(_plot, isNot(paints..path()));

      runner.release();
      await tester.pump();
      expect(_inChart(emptyDash), findsNothing);
      expect(
        _plot,
        paints
          ..path(style: PaintingStyle.fill)
          ..path(style: PaintingStyle.fill)
          ..path(style: PaintingStyle.stroke),
      );

      // A changed input removes the old fan at once.
      await _type(tester, 'wr', '30');
      expect(_inChart(emptyDash), findsOneWidget);
      expect(_plot, isNot(paints..path()));
      await tester.pump(slowDebounce);
      runner.release();
      await tester.pump();
      expect(_plot, paints..path());
      expect(tester.takeException(), isNull);
    });

    testWidgets('$tag: invalid, missing or rejected inputs: empty frame',
        (tester) async {
      final runner = _ManualRunner();
      await _pumpScreen(tester, locale, runner);
      runner.release();
      await tester.pump();

      for (final text in ['abc', '']) {
        await _type(tester, 'wr', text);
        expect(_inChart(s.chartEmpty), findsOneWidget, reason: text);
        expect(_plot, isNot(paints..path()), reason: text);
      }

      // A core message (win rate out of range).
      await _type(tester, 'wr', '100');
      await tester.pump(slowDebounce);
      runner.release();
      await tester.pump();
      expect(_inChart(s.chartEmpty), findsOneWidget);
      expect(_plot, isNot(paints..path()));
    });

    testWidgets('$tag: hover reads the first and last trade left to right',
        (tester) async {
      final runner = _ManualRunner();
      await _pumpScreen(tester, locale, runner);
      runner.release();
      await tester.pump();
      final data = FanChartData.fromCtx(
        (runCalcById(monteCarloId, runner.calls.last, const Settings())
                as CalcCells)
            .ctx,
      )!;
      String at(int i) => s.chartFanReadout(
            data.idxs[i],
            chartNumber(fmtMoney(data.p50[i])),
            chartNumber(fmtMoney(data.p5[i])),
            chartNumber(fmtMoney(data.p95[i])),
          );

      final rect = tester.getRect(_plot);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(rect.centerLeft + const Offset(2, 0));
      await tester.pump();
      expect(tester.widget<Text>(_readout).data, at(0));

      await mouse.moveTo(rect.centerRight - const Offset(2, 0));
      await tester.pump();
      expect(tester.widget<Text>(_readout).data, at(data.idxs.length - 1));
    });

    for (final width in [360.0, 840.0, 1280.0]) {
      testWidgets('$tag $width: the chart fits', (tester) async {
        final runner = _ManualRunner();
        await _pumpScreen(tester, locale, runner, width: width);
        runner.release();
        await tester.pump();
        final box = tester.getRect(_plot);
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(width));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
