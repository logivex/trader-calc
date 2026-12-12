import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/journal/journal_providers.dart';
import 'package:trader_calc_app/features/journal/journal_repository.dart';
import 'package:trader_calc_app/features/journal/journal_screen.dart';
import 'package:trader_calc_app/features/journal/journal_trade.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/shell/workspace.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_calc_app/widgets/widgets.dart';

const _locales = [Locale('en'), Locale('fa')];

JournalTrade _trade(int id, double pnl, [double? r]) => JournalTrade(
      id: id,
      ts: '2026-12-13 09:05',
      symbol: 'BTC',
      side: TradeSide.long,
      entry: 1,
      exit: 1,
      quantity: 1,
      fee: 0,
      risk: null,
      note: '',
      pnl: pnl,
      r: r,
    );

/// Python reference: wins 100, 30, 75.5; losses 50, 20 (R given).
final _mixed = [
  _trade(1, 100, 2),
  _trade(2, -50, -1),
  _trade(3, 30, 0.6),
  _trade(4, -20, -0.4),
  _trade(5, 75.5, 1.51),
];

/// Holds `load` until [gate] is completed (when there is one).
class _GatedRepository extends InMemoryJournalRepository {
  Completer<void>? gate;

  @override
  Future<List<JournalTrade>> load() async {
    await gate?.future;
    return super.load();
  }
}

Future<void> _pump(
  WidgetTester tester,
  Locale locale,
  List<Override> overrides, {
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
        ...overrides,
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
        home: const Scaffold(body: JournalScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Override _trades(List<JournalTrade> trades) =>
    journalTradesProvider.overrideWith((ref) async => trades);

Finder _row(int i) => find.byKey(JournalScreen.figureKey(i));

/// All the texts of a row in reading order: the label, then the value pieces.
String _rowText(WidgetTester tester, int i) => [
      for (final t in tester.widgetList<Text>(
        find.descendant(of: _row(i), matching: find.byType(Text)),
      ))
        t.data ?? '',
    ].join();

List<String> _rows(WidgetTester tester) =>
    [for (var i = 0; i < 6; i++) _rowText(tester, i)];

/// Colour of the value (the first value piece, after the label) of a row.
Color? _valueColor(WidgetTester tester, int i) {
  final texts = tester
      .widgetList<Text>(
        find.descendant(of: _row(i), matching: find.byType(Text)),
      )
      .toList();
  return texts[1].style?.color;
}

TraderColors _colors(WidgetTester tester) =>
    tester.element(find.byType(JournalScreen)).colors;

ChartData? _chartData(WidgetTester tester) =>
    tester.widget<ChartFrame>(find.byType(ChartFrame)).data;

const _minus = '\u2212';

void main() {
  for (final locale in _locales) {
    final s = S(locale);
    final tag = locale.languageCode;

    group('journal screen ($tag)', () {
      testWidgets('empty journal: six labels, dashes, an empty chart',
          (tester) async {
        await _pump(tester, locale, [_trades(const [])]);

        expect(_rows(tester), [
          '${s.journalTrades}$emptyDash',
          '${s.journalWinRate}$emptyDash',
          '${s.journalNet}$emptyDash',
          '${s.journalProfitFactor}$emptyDash',
          '${s.journalExpectancy}$emptyDash',
          '${s.journalMaxDrawdown}$emptyDash',
        ]);
        expect(find.text(s.journalTitle), findsOneWidget);
        expect(find.text(s.journalSubtitle), findsOneWidget);
        expect(find.text(s.chartEquityTitle), findsOneWidget);
        expect(find.text(s.chartEquityEmpty), findsOneWidget);
        expect(_chartData(tester), isNull);
        expect(find.byKey(JournalScreen.noticeKey), findsOneWidget);
        expect(find.text(s.journalLoadFailed), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('trades with R: the figures of the reference',
          (tester) async {
        await _pump(tester, locale, [_trades(_mixed)]);

        expect(_rows(tester), [
          '${s.journalTradesSplit(3, 2)}5',
          '${s.journalWinRate}60.0%',
          '${s.journalNet}+135.50',
          '${s.journalProfitFactor}2.94',
          '${s.journalAvgR}+0.54R',
          '${s.journalMaxDrawdown}50.00',
        ]);
        expect(find.text(s.chartEquityEmpty), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('trades without R: expectancy per trade, true minus',
          (tester) async {
        await _pump(tester, locale, [
          _trades([_trade(1, 1234.5), _trade(2, -1500.75)]),
        ]);

        expect(_rows(tester), [
          '${s.journalTradesSplit(1, 1)}2',
          '${s.journalWinRate}50.0%',
          '${s.journalNet}${_minus}266.25',
          '${s.journalProfitFactor}0.82',
          '${s.journalExpectancyPerTrade}${_minus}133.12',
          '${s.journalMaxDrawdown}1,500.75',
        ]);
      });

      testWidgets('wins only: profit factor reads as the word for inf',
          (tester) async {
        await _pump(tester, locale, [
          _trades([_trade(1, 10), _trade(2, 20)]),
        ]);

        expect(_rowText(tester, 3),
            '${s.journalProfitFactor}${s.journalInfinite}');
        expect(_rowText(tester, 5), '${s.journalMaxDrawdown}0.00');
      });

      testWidgets('only the four emphasised figures take their tone',
          (tester) async {
        // Win rate 33.3% (warn), net +, profit factor > 1.5 (pos), max
        // drawdown > 0 (neg in the reference, plain here).
        await _pump(tester, locale, [
          _trades([_trade(1, 1234.5), _trade(2, -200.25), _trade(3, 0)]),
        ]);
        final c = _colors(tester);

        expect(_valueColor(tester, 0), c.text); // trades: neutral
        expect(_valueColor(tester, 1), c.warn); // win rate 33.3%
        expect(_valueColor(tester, 2), c.pos); // net
        expect(_valueColor(tester, 3), c.pos); // profit factor 6.16
        expect(_valueColor(tester, 4), c.pos); // expectancy
        expect(_valueColor(tester, 5), c.text); // max drawdown stays plain
      });

      testWidgets('a losing journal is neg where the tone says so',
          (tester) async {
        await _pump(tester, locale, [
          _trades([_trade(1, -10, -1), _trade(2, -5, -0.5)]),
        ]);
        final c = _colors(tester);

        expect(_valueColor(tester, 1), c.warn); // 0.0%
        expect(_valueColor(tester, 2), c.neg);
        expect(_valueColor(tester, 3), c.neg); // 0.00
        expect(_valueColor(tester, 4), c.neg); // -0.75R
        expect(_rowText(tester, 4), '${s.journalAvgR}${_minus}0.75R');
      });

      testWidgets('the equity chart: the curve, its labels and the end dot',
          (tester) async {
        await _pump(tester, locale, [_trades(_mixed)]);

        final data = _chartData(tester)!;
        expect(data.values, [0.0, 100.0, 50.0, 80.0, 60.0, 135.5]);
        expect(data.startLabel, s.chartStart);
        expect(data.endLabel, s.chartTradeCount(5));
        expect(data.reference, 0);
        expect(data.endDotTone, ChartDotTone.pos);
        expect(data.readout(0), s.chartStart);
        expect(data.readout(2), s.chartEquityReadout(2, '+50.00'));
        expect(data.readout(5), s.chartEquityReadout(5, '+135.50'));
      });

      testWidgets('a losing curve ends with a neg dot and a true minus',
          (tester) async {
        await _pump(tester, locale, [
          _trades([_trade(1, -10), _trade(2, 4)]),
        ]);

        final data = _chartData(tester)!;
        expect(data.values, [0.0, -10.0, -6.0]);
        expect(data.endDotTone, ChartDotTone.neg);
        expect(
          data.readout(2),
          s.chartEquityReadout(2, '${_minus}6.00'),
        );
      });

      testWidgets('one trade is enough for a curve', (tester) async {
        await _pump(tester, locale, [
          _trades([_trade(1, 5)]),
        ]);

        final data = _chartData(tester)!;
        expect(data.values, [0.0, 5.0]);
        expect(data.endLabel, s.chartTradeCount(1));
      });

      testWidgets('hover on the plot shows Start, then Trade n',
          (tester) async {
        await _pump(tester, locale, [_trades(_mixed)]);
        final plot = find.byKey(ChartFrame.plotKey);
        final rect = tester.getRect(plot);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);

        await mouse.moveTo(rect.centerLeft + const Offset(2, 0));
        await tester.pump();
        expect(
          tester.widget<Text>(find.byKey(ChartFrame.readoutKey)).data,
          s.chartStart,
        );

        await mouse.moveTo(rect.centerRight - const Offset(2, 0));
        await tester.pump();
        expect(
          tester.widget<Text>(find.byKey(ChartFrame.readoutKey)).data,
          s.chartEquityReadout(5, '+135.50'),
        );
      });

      testWidgets('loading: dashes and an empty chart, then the figures',
          (tester) async {
        final gate = Completer<List<JournalTrade>>();
        await _pump(tester, locale, [
          journalTradesProvider.overrideWith((ref) => gate.future),
        ]);

        expect(_rows(tester), [
          '${s.journalTrades}$emptyDash',
          '${s.journalWinRate}$emptyDash',
          '${s.journalNet}$emptyDash',
          '${s.journalProfitFactor}$emptyDash',
          '${s.journalExpectancy}$emptyDash',
          '${s.journalMaxDrawdown}$emptyDash',
        ]);
        expect(_chartData(tester), isNull);
        expect(find.text(s.chartEquityEmpty), findsNothing);

        gate.complete(_mixed);
        await tester.pumpAndSettle();
        expect(_rowText(tester, 2), '${s.journalNet}+135.50');
        expect(_chartData(tester), isNotNull);
      });

      testWidgets('a storage failure: a notice, dashes, no chart',
          (tester) async {
        await _pump(tester, locale, [
          journalTradesProvider.overrideWith(
            (ref) => Future<List<JournalTrade>>.error(StateError('disk')),
          ),
        ]);

        expect(find.text(s.journalLoadFailed), findsOneWidget);
        expect(_rowText(tester, 2), '${s.journalNet}$emptyDash');
        expect(_chartData(tester), isNull);
        expect(tester.takeException(), isNull);
      });

      testWidgets('reads the repository and never shows stale numbers',
          (tester) async {
        final repository = _GatedRepository();
        await repository.add(
          TradeDraft.parse(
            side: TradeSide.long,
            entry: '100',
            exit: '110',
            quantity: '1',
            risk: '5',
          ),
        );
        await repository.add(
          TradeDraft.parse(
            side: TradeSide.short,
            entry: '100',
            exit: '110',
            quantity: '1',
          ),
        );
        await _pump(tester, locale, [
          journalRepositoryProvider.overrideWith((ref) => repository),
        ]);

        expect(_rowText(tester, 0), '${s.journalTradesSplit(1, 1)}2');
        // A total of zero has no sign on screen.
        expect(_rowText(tester, 2), '${s.journalNet}0.00');
        expect(_rowText(tester, 4), '${s.journalAvgR}+2.00R');
        expect(_chartData(tester)!.values, [0.0, 10.0, 0.0]);

        // A reload that is still waiting blanks everything.
        repository.gate = Completer<void>();
        final container = ProviderScope.containerOf(
            tester.element(find.byType(JournalScreen)));
        container.invalidate(journalTradesProvider);
        // The first pump runs the provider refresh (a microtask) and only then
        // marks the screen dirty, so the loading frame is built by the second.
        await tester.pump();
        await tester.pump();
        expect(_rowText(tester, 0), '${s.journalTrades}$emptyDash');
        expect(_rowText(tester, 2), '${s.journalNet}$emptyDash');
        expect(_chartData(tester), isNull);

        await repository.add(
          TradeDraft.parse(
            side: TradeSide.long,
            entry: '100',
            exit: '120',
            quantity: '1',
          ),
        );
        repository.gate!.complete();
        await tester.pumpAndSettle();
        expect(_rowText(tester, 0), '${s.journalTradesSplit(2, 1)}3');
        expect(_rowText(tester, 2), '${s.journalNet}+20.00');
        expect(_chartData(tester)!.values, [0.0, 10.0, 0.0, 20.0]);
      });

      for (final width in [360.0, 640.0, 840.0, 1280.0]) {
        testWidgets('no overflow at ${width.toInt()} px', (tester) async {
          await _pump(tester, locale, [_trades(_mixed)], width: width);
          expect(tester.takeException(), isNull);
          expect(_rowText(tester, 2), '${s.journalNet}+135.50');
          expect(find.byKey(ChartFrame.plotKey), findsOneWidget);
        });
      }

      testWidgets('the chart sits beside the figures from 640, below at 360',
          (tester) async {
        await _pump(tester, locale, [_trades(_mixed)], width: 1280);
        final wideRow = tester.getRect(_row(0));
        final wideChart = tester.getRect(find.byType(ChartFrame));
        expect(wideChart.top, lessThan(wideRow.bottom));
        expect(wideChart.left, isNot(wideRow.left));

        await _pump(tester, locale, [_trades(_mixed)], width: 360);
        final narrowRow = tester.getRect(_row(5));
        final narrowChart = tester.getRect(find.byType(ChartFrame));
        expect(narrowChart.top, greaterThanOrEqualTo(narrowRow.bottom));
      });
    });
  }

  testWidgets('the Journal section of the shell opens the journal screen',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const s = S(Locale('en'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localeProvider.overrideWith((ref) => const Locale('en')),
          _trades(_mixed),
        ],
        child: const TraderCalcApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(JournalScreen), findsNothing);

    await tester.tap(find.text(s.navJournal));
    await tester.pumpAndSettle();

    expect(find.byType(JournalScreen), findsOneWidget);
    expect(find.byType(SectionPlaceholder), findsNothing);
    expect(find.text(s.journalTitle), findsOneWidget);
    expect(_rowText(tester, 2), '${s.journalNet}+135.50');
    expect(tester.takeException(), isNull);
  });
}
