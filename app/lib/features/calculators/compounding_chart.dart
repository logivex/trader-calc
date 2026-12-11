import 'package:flutter/widgets.dart';
import 'package:trader_core/trader_core.dart';

import '../../l10n/strings.dart';
import '../../widgets/widgets.dart';

/// The compounding curve (Python `draw_curve`): the balance after each period,
/// from the core's `ctx['curve']`. Without a result the frame is empty.
class CompoundingChart extends StatelessWidget {
  const CompoundingChart({super.key, required this.s, required this.result});

  final S s;
  final CalcCells? result;

  @override
  Widget build(BuildContext context) {
    final raw = result?.ctx['curve'];
    final curve = raw is List<double> ? raw : null;
    return ChartFrame(
      title: s.chartCompTitle,
      emptyText: s.chartEmpty,
      data: curve == null
          ? null
          : ChartData(
              values: curve,
              startLabel: s.chartStart,
              endLabel: s.chartPeriod(curve.length - 1),
              readout: (i) =>
                  s.chartReadout(i, chartNumber(fmtMoney(curve[i]))),
            ),
    );
  }
}
