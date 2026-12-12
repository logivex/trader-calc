import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/features/journal/journal_screen.dart';
import 'package:trader_calc_app/features/journal/journal_stats_view.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_core/trader_core.dart';

const _en = S(Locale('en'));
const _fa = S(Locale('fa'));

final _persianLetters = RegExp(r'[\u0600-\u06FF]');

/// `(pnl, r)` of each trade, oldest first.
typedef _T = (double, double?);

List<Trade> _trades(List<_T> list) => [
      for (final (pnl, r) in list) Trade(pnl: pnl, r: r),
    ];

/// `label | text | tone` of every figure, with the label as the enum name.
List<String> _lines(List<_T> list) => [
      for (final f in journalFigures(journalStats(_trades(list))))
        '${f.label.name}|${f.text}|${f.tone.name}',
    ];

void main() {
  // The expected values were produced by the reference: its `journal_stats`,
  // `money`, `smoney` and `tone`, with the card texts of `JournalPage.refresh`
  // (reference/trader_calc.py, line 2107) rebuilt in a throwaway script.
  group('figures follow JournalPage.refresh', () {
    test('trades with R: Avg R per trade replaces Expectancy', () {
      expect(
        _lines(const [
          (100.0, 2.0),
          (-50.0, -1.0),
          (30.0, 0.6),
          (-20.0, -0.4),
          (75.5, 1.51),
        ]),
        [
          'trades|5|neu',
          'winRate|60.0%|pos',
          'netPnl|+135.50|pos',
          'profitFactor|2.94|pos',
          'avgR|+0.54R|pos',
          'maxDrawdown|50.00|neg',
        ],
      );
    });

    test('trades without R: Expectancy / trade, money with separators', () {
      expect(
        _lines(const [(1234.5, null), (-200.25, null), (-0.0, null)]),
        [
          'trades|3|neu',
          'winRate|33.3%|warn',
          'netPnl|+1,034.25|pos',
          'profitFactor|6.16|pos',
          'expectancyPerTrade|+344.75|pos',
          'maxDrawdown|200.25|neg',
        ],
      );
    });

    test('wins only: profit factor is inf, no drawdown is neutral', () {
      final lines = _lines(const [(10.0, null), (20.0, null)]);
      expect(lines, [
        'trades|2|neu',
        'winRate|100.0%|pos',
        'netPnl|+30.00|pos',
        'profitFactor|inf|pos',
        'expectancyPerTrade|+15.00|pos',
        'maxDrawdown|0.00|neu',
      ]);
      final pf = journalFigures(journalStats(_trades(const [(10.0, null)])))[3];
      expect(pf.infinite, isTrue);
    });

    test('losses only: win rate warns, profit factor 0.00 is neg', () {
      expect(
        _lines(const [(-10.0, -1.0), (-5.0, -0.5)]),
        [
          'trades|2|neu',
          'winRate|0.0%|warn',
          'netPnl|-15.00|neg',
          'profitFactor|0.00|neg',
          'avgR|-0.75R|neg',
          'maxDrawdown|15.00|neg',
        ],
      );
    });

    test('a zero trade: +0.00 is neutral, 0.00 profit factor is neg', () {
      expect(
        _lines(const [(0.0, null)]),
        [
          'trades|1|neu',
          'winRate|0.0%|warn',
          'netPnl|+0.00|neu',
          'profitFactor|0.00|neg',
          'expectancyPerTrade|+0.00|neu',
          'maxDrawdown|0.00|neu',
        ],
      );
    });

    test('profit factor has no thousands separator, drawdown has', () {
      expect(
        _lines(const [(5000.0, null), (-2.0, null)])[3],
        'profitFactor|2500.00|pos',
      );
      expect(
        _lines(const [(-1234567.891, null), (5.0, null)]),
        [
          'trades|2|neu',
          'winRate|50.0%|pos',
          'netPnl|-1,234,562.89|neg',
          'profitFactor|0.00|neg',
          'expectancyPerTrade|-617,281.45|neg',
          'maxDrawdown|1,234,567.89|neg',
        ],
      );
    });

    test('profit factor 1.00 warns; win rate of exactly 50% is pos', () {
      expect(
        _lines(const [(10.0, null), (-10.0, null)]),
        [
          'trades|2|neu',
          'winRate|50.0%|pos',
          'netPnl|+0.00|neu',
          'profitFactor|1.00|warn',
          'expectancyPerTrade|+0.00|neu',
          'maxDrawdown|10.00|neg',
        ],
      );
    });

    test('the trades figure carries the wins and losses', () {
      final f = journalFigures(
        journalStats(_trades(const [(1.0, null), (-1.0, null), (2.0, null)])),
      ).first;
      expect((f.wins, f.losses), (2, 1));
      // A zero trade is neither a win nor a loss (Python `0W 0L` for one).
      final z =
          journalFigures(journalStats(_trades(const [(0.0, null)]))).first;
      expect((z.wins, z.losses), (0, 0));
    });

    test('an empty journal: the six base labels and no values', () {
      final figures = journalFigures(null);
      expect([
        for (final f in figures) f.label
      ], [
        JournalLabel.trades,
        JournalLabel.winRate,
        JournalLabel.netPnl,
        JournalLabel.profitFactor,
        JournalLabel.expectancy,
        JournalLabel.maxDrawdown,
      ]);
      expect([for (final f in figures) f.text], everyElement(isNull));
      expect(figures.first.wins, isNull);
      expect(journalStats(const []), isNull);
    });

    test('emphasis: the four figures whose tone changes with the data', () {
      expect(JournalFigureIndex.emphasis, [1, 2, 3, 4]);
      expect(JournalFigureIndex.emphasis, isNot(contains(0)));
      expect(JournalFigureIndex.emphasis, isNot(contains(5)));
      expect(JournalFigureIndex.emphasis.length, lessThanOrEqualTo(4));
    });
  });

  group('equity curve (Python draw_equity)', () {
    test('is the running total from 0 and needs two points', () {
      final stats = journalStats(
        _trades(const [
          (100.0, 2.0),
          (-50.0, -1.0),
          (30.0, 0.6),
          (-20.0, -0.4),
          (75.5, 1.51),
        ]),
      );
      expect(equityCurve(stats), [0.0, 100.0, 50.0, 80.0, 60.0, 135.5]);
      expect(equityCurve(null), isNull);
    });

    test('a total that overflowed has no curve', () {
      final stats = journalStats(
        _trades(const [(1.7e308, null), (1.7e308, null)]),
      );
      expect(stats!.eq.last.isInfinite, isTrue);
      expect(equityCurve(stats), isNull);
    });
  });

  group('texts', () {
    test('English labels are the Python labels', () {
      String label(JournalFigure f) => journalLabelText(_en, f);
      final withR = journalFigures(
        journalStats(_trades(const [(1.0, 1.0), (-1.0, -1.0), (2.0, 2.0)])),
      );
      expect([
        for (final f in withR) label(f)
      ], [
        'Trades - 2W 1L',
        'Win rate',
        'Net P&L',
        'Profit factor',
        'Avg R per trade',
        'Max drawdown',
      ]);
      final withoutR = journalFigures(
        journalStats(_trades(const [(1.0, null)])),
      );
      expect(label(withoutR[4]), 'Expectancy / trade');
      expect([
        for (final f in journalFigures(null)) label(f)
      ], [
        'Trades',
        'Win rate',
        'Net P&L',
        'Profit factor',
        'Expectancy',
        'Max drawdown',
      ]);
    });

    test('every label has Persian words and the counts are isolated', () {
      final all = [
        ...journalFigures(null),
        ...journalFigures(
          journalStats(_trades(const [(1.0, 1.0), (-1.0, -1.0)])),
        ),
        ...journalFigures(journalStats(_trades(const [(1.0, null)]))),
      ];
      for (final f in all) {
        final fa = journalLabelText(_fa, f);
        expect(_persianLetters.hasMatch(fa), isTrue, reason: f.label.name);
        expect(fa, isNot(journalLabelText(_en, f)), reason: f.label.name);
      }
      expect(
        _fa.journalTradesSplit(3, 12),
        contains('\u20663\u2069'),
      );
      expect(_fa.journalTradesSplit(3, 12), contains('\u206612\u2069'));
    });

    test('screen and chart texts exist in both languages', () {
      for (final get in <String Function(S)>[
        (s) => s.journalTitle,
        (s) => s.journalSubtitle,
        (s) => s.journalLoadFailed,
        (s) => s.journalInfinite,
        (s) => s.chartEquityTitle,
        (s) => s.chartEquityEmpty,
        (s) => s.chartTradeCount(5),
        (s) => s.chartEquityReadout(2, '+50.00'),
      ]) {
        final en = get(_en);
        final fa = get(_fa);
        expect(en.trim(), isNotEmpty);
        expect(_persianLetters.hasMatch(en), isFalse, reason: en);
        expect(_persianLetters.hasMatch(fa), isTrue, reason: fa);
      }
    });

    test('Python wording: empty chart, title, trade count', () {
      expect(_en.chartEquityEmpty, 'Log trades to see your equity curve');
      expect(_en.journalTitle, 'Trade journal');
      expect(
        _en.journalSubtitle,
        'Log closed trades. Stats and the equity curve build themselves.',
      );
      expect(_en.chartTradeCount(5), '5 trades');
      // Python prints "1 trades"; one trade is singular here.
      expect(_en.chartTradeCount(1), '1 trade');
      expect(_fa.chartTradeCount(5), contains('\u20665\u2069'));
    });

    test('readout: point 0 is the start, then Trade n and the total', () {
      expect(_en.chartEquityReadout(0, '0.00'), 'Start');
      expect(_fa.chartEquityReadout(0, '0.00'), _fa.chartStart);
      expect(_en.chartEquityReadout(2, '+50.00'), 'Trade 2:  +50.00');
      expect(
          _fa.chartEquityReadout(2, '+50.00'), contains('\u2066+50.00\u2069'));
    });
  });
}
