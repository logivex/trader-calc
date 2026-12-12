/// The six figures of the journal (Python `JournalPage.refresh`): which label,
/// which core text and which tone each one gets. Pure: no widgets, no
/// user-visible words (the app translates [JournalLabel]).
library;

import 'package:trader_core/trader_core.dart';

/// What a figure is called. [avgR] and [expectancyPerTrade] replace
/// [expectancy] as soon as the journal has (or has no) R multiples.
enum JournalLabel {
  trades,
  winRate,
  netPnl,
  profitFactor,
  expectancy,
  avgR,
  expectancyPerTrade,
  maxDrawdown,
}

/// Places of the six figures in [journalFigures] (Python `self.cards`).
abstract final class JournalFigureIndex {
  static const int trades = 0;
  static const int winRate = 1;
  static const int net = 2;
  static const int profitFactor = 3;
  static const int expectancy = 4;
  static const int maxDrawdown = 5;

  /// Figures that are coloured by their tone (docs/DESIGN.md C2: at most four
  /// toned cells). The number of trades is always neutral and the maximum
  /// drawdown is red whenever there is any drawdown, so both stay plain.
  static const List<int> emphasis = [winRate, net, profitFactor, expectancy];
}

/// One figure. [text] is the core-style text (Western digits, `-` for a minus
/// sign, what is copied); `null` when the journal has no trades.
class JournalFigure {
  const JournalFigure(
    this.label,
    this.text,
    this.tone, {
    this.wins,
    this.losses,
    this.infinite = false,
  });

  final JournalLabel label;
  final String? text;
  final Tone tone;

  /// Only on the trades figure of a journal with trades: `Trades - 3W 2L`.
  final int? wins;
  final int? losses;

  /// The profit factor of a journal with wins and no losses; [text] is `inf`.
  final bool infinite;
}

/// The six figures in Python's order: trades, win rate, net P&L, profit
/// factor, expectancy, max drawdown. An empty journal (`stats == null`) has
/// the base labels and no values.
List<JournalFigure> journalFigures(JournalStats? stats) {
  if (stats == null) {
    return const [
      JournalFigure(JournalLabel.trades, null, Tone.neu),
      JournalFigure(JournalLabel.winRate, null, Tone.neu),
      JournalFigure(JournalLabel.netPnl, null, Tone.neu),
      JournalFigure(JournalLabel.profitFactor, null, Tone.neu),
      JournalFigure(JournalLabel.expectancy, null, Tone.neu),
      JournalFigure(JournalLabel.maxDrawdown, null, Tone.neu),
    ];
  }
  final pf = stats.pf;
  final avgR = stats.avgR;
  return [
    JournalFigure(
      JournalLabel.trades,
      '${stats.n}',
      Tone.neu,
      wins: stats.wins,
      losses: stats.losses,
    ),
    JournalFigure(
      JournalLabel.winRate,
      // Python `f"{wr:.1f}%"`: no thousands separator.
      '${fmtFixed(stats.wr, 1, grouping: false)}%',
      stats.wr >= 50 ? Tone.pos : Tone.warn,
    ),
    JournalFigure(
      JournalLabel.netPnl,
      fmtSMoney(stats.net),
      Tone.parse(toneOf(stats.net)),
    ),
    JournalFigure(
      JournalLabel.profitFactor,
      // Python `f"{pf:.2f}"`: no thousands separator.
      pf.isInfinite ? 'inf' : fmtFixed(pf, 2, grouping: false),
      pf >= 1.5
          ? Tone.pos
          : pf >= 1
              ? Tone.warn
              : Tone.neg,
      infinite: pf.isInfinite,
    ),
    if (avgR != null)
      JournalFigure(
        JournalLabel.avgR,
        '${fmtFixed(avgR, 2, grouping: false, showPlus: true)}R',
        Tone.parse(toneOf(avgR)),
      )
    else
      JournalFigure(
        JournalLabel.expectancyPerTrade,
        fmtSMoney(stats.exp),
        Tone.parse(toneOf(stats.exp)),
      ),
    JournalFigure(
      JournalLabel.maxDrawdown,
      fmtMoney(stats.mdd),
      stats.mdd > 0 ? Tone.neg : Tone.neu,
    ),
  ];
}

/// The equity curve of [stats], or `null` when it cannot be drawn: Python
/// `draw_equity` needs two points, and a sum that overflowed (infinite or NaN)
/// has no place on a scale.
List<double>? equityCurve(JournalStats? stats) {
  final eq = stats?.eq;
  if (eq == null || eq.length < 2) return null;
  for (final v in eq) {
    if (!v.isFinite) return null;
  }
  return eq;
}
