import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../../app.dart';
import '../../l10n/strings.dart';
import '../../shell/workspace.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import '../calculators/calc_layout.dart';
import 'equity_chart.dart';
import 'journal_file_actions.dart';
import 'journal_providers.dart';
import 'journal_stats_view.dart';

/// The words of a figure's label, in the language of [s]. The label of the
/// trades figure carries the wins and losses; the expectancy figure is named
/// after what it shows (Python `set_label`).
String journalLabelText(S s, JournalFigure f) => switch (f.label) {
      JournalLabel.trades => f.wins == null || f.losses == null
          ? s.journalTrades
          : s.journalTradesSplit(f.wins!, f.losses!),
      JournalLabel.winRate => s.journalWinRate,
      JournalLabel.netPnl => s.journalNet,
      JournalLabel.profitFactor => s.journalProfitFactor,
      JournalLabel.expectancy => s.journalExpectancy,
      JournalLabel.avgR => s.journalAvgR,
      JournalLabel.expectancyPerTrade => s.journalExpectancyPerTrade,
      JournalLabel.maxDrawdown => s.journalMaxDrawdown,
    };

/// The Journal section so far: CSV export and import, the six stat figures and
/// the equity curve of the stored trades. The form and the trade list are not
/// part of it yet.
///
/// Until the trades are read, and when they cannot be read, the figures are
/// em dashes and the chart is empty: an old number is never shown.
class JournalScreen extends ConsumerWidget {
  const JournalScreen({super.key});

  static const noticeKey = ValueKey<String>('journal-notice');
  static Key figureKey(int index) => ValueKey('journal-figure-$index');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final trades = ref.watch(journalTradesProvider);
    final type = context.type;

    // A reload or a failed read may still carry the previous trades: they are
    // not shown (docs/DESIGN.md section 8, stale numbers are never shown).
    final loading = trades.isLoading;
    final failed = trades.hasError;
    final read = loading || failed ? null : trades.valueOrNull;
    final stats = read == null ? null : journalStats(read);
    final figures = journalFigures(stats);
    final values = [
      for (final f in figures) f.text == null ? null : _value(s, f),
    ];

    final figuresPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Notice(
          key: noticeKey,
          text: failed ? s.journalLoadFailed : null,
        ),
        DecimalColumn(
          values: [
            for (final v in values)
              if (v != null) v,
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < figures.length; i++)
                ResultRow(
                  key: figureKey(i),
                  label: journalLabelText(s, figures[i]),
                  value: values[i],
                  emphasized: JournalFigureIndex.emphasis.contains(i),
                ),
            ],
          ),
        ),
      ],
    );
    final chart = EquityChart(
      s: s,
      curve: equityCurve(stats),
      emptyText: loading ? emptyDash : null,
    );

    return WorkspaceFrame(
      child: LayoutBuilder(
        builder: (context, box) {
          // The workspace adds an outer padding of Gap.lg on both sides.
          final wide = box.maxWidth + 2 * Gap.lg >= CalcLayout.twoColumnFrom;
          final Widget panes;
          if (wide) {
            final room = box.maxWidth - CalcLayout.gutter;
            panes = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: math.min(CalcLayout.resultsWidth, room / 2),
                  child: figuresPane,
                ),
                const SizedBox(width: CalcLayout.gutter),
                Expanded(child: chart),
              ],
            );
          } else {
            panes = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [figuresPane, const SizedBox(height: Gap.lg), chart],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.journalTitle, style: type.title),
              const SizedBox(height: Gap.xs),
              Text(s.journalSubtitle, style: type.caption),
              const SizedBox(height: Gap.mid),
              const JournalFileActions(),
              const SizedBox(height: Gap.lg),
              panes,
            ],
          );
        },
      ),
    );
  }
}

ResultValue _value(S s, JournalFigure f) => ResultValue(
      f.text!,
      f.tone,
      words: f.infinite ? s.journalInfinite : null,
    );
