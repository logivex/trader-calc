import 'package:flutter/widgets.dart';
import 'package:trader_core/trader_core.dart';

import '../../l10n/strings.dart';
import '../../widgets/widgets.dart';

/// The equity curve of the journal (Python `draw_equity`): the running total
/// of the trades' P&L, from 0 at the start, with a level line at 0 when the
/// curve crosses it and a dot at the end that is pos or neg by the final total.
///
/// [curve] is `journalStats.eq` (`n + 1` points); without two points the frame
/// stays and says what to do. While the trades are loading the caller passes
/// `null` and [emptyText] a dash, so an old curve is never shown.
class EquityChart extends StatelessWidget {
  const EquityChart({
    super.key,
    required this.s,
    required this.curve,
    this.emptyText,
  });

  final S s;
  final List<double>? curve;

  /// Replaces the "log trades" caption (the loading state).
  final String? emptyText;

  ChartData _chart(List<double> eq) {
    return ChartData(
      values: eq,
      startLabel: s.chartStart,
      endLabel: s.chartTradeCount(eq.length - 1),
      readout: (i) => s.chartEquityReadout(i, chartNumber(fmtSMoney(eq[i]))),
      reference: 0,
      endDotTone: eq.last >= 0 ? ChartDotTone.pos : ChartDotTone.neg,
    );
  }

  @override
  Widget build(BuildContext context) {
    final eq = curve;
    return ChartFrame(
      title: s.chartEquityTitle,
      emptyText: emptyText ?? s.chartEquityEmpty,
      data: eq == null || eq.length < 2 ? null : _chart(eq),
    );
  }
}
