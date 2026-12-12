import 'package:flutter/widgets.dart';
import 'package:trader_core/trader_core.dart';

import '../../l10n/strings.dart';
import '../../widgets/widgets.dart';
import 'fan_chart_data.dart';

/// The Monte Carlo fan chart (Python `draw_fan`): the 5-95% and 25-75% bands,
/// the median line, the starting balance and the end labels p95, p50 and p5.
///
/// Without a result the frame is empty; while the simulation is [calculating]
/// it shows a dash (docs/DESIGN.md section 8, Loading), never an old fan.
class FanChart extends StatelessWidget {
  const FanChart({
    super.key,
    required this.s,
    required this.result,
    required this.calculating,
  });

  final S s;
  final CalcCells? result;
  final bool calculating;

  ChartData _chart(FanChartData data) {
    String money(double x) => chartNumber(fmtMoney(x));
    return ChartData(
      values: data.p50,
      startLabel: s.chartTrade(0),
      endLabel: s.chartTrade(data.idxs.last),
      readout: (i) => s.chartFanReadout(
        data.idxs[i],
        money(data.p50[i]),
        money(data.p5[i]),
        money(data.p95[i]),
      ),
      bands: [
        ChartBand(low: data.p5, high: data.p95),
        ChartBand(low: data.p25, high: data.p75, inner: true),
      ],
      reference: data.start,
      // Only the median is accented: the outer two name constant edges, not a
      // profit or a loss (docs/DESIGN.md C1 and C2).
      marks: (
        ChartMark(s.chartPercentile(95), data.p95.last),
        ChartMark(s.chartPercentile(50), data.p50.last, accent: true),
        ChartMark(s.chartPercentile(5), data.p5.last),
      ),
      endDot: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cells = result;
    final data = cells == null ? null : FanChartData.fromCtx(cells.ctx);
    return ChartFrame(
      title: s.chartFanTitle,
      emptyText: calculating ? emptyDash : s.chartEmpty,
      data: data == null ? null : _chart(data),
    );
  }
}
