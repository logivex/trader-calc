import 'dart:math' as math;

import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_comp` (reference/trader_calc.py): compounding.
///
/// Python `int(v["n"])` truncates and runs BEFORE any validation, so a
/// non-finite `n` raises first (`inf` -> OverflowError, `nan` -> ValueError).
CalcOutcome cComp(Map<String, Object?> v, Settings s) {
  final start = v['start'] as double;
  final g = (v['g'] as double) / 100;
  final nIn = v['n'] as double;
  if (nIn.isNaN) throw const CalcRaise('ValueError');
  if (nIn.isInfinite) throw const CalcRaise('OverflowError');
  // Truncated but kept as a double: n can be astronomically large and is
  // only turned into an int after the 1..1000 range check.
  final nT = nIn.truncateToDouble();
  // Python `v["add"] or 0`: None and 0 / -0.0 all become int 0.
  final addIn = v['add'] as double?;
  final add = (addIn == null || addIn == 0) ? 0.0 : addIn;
  if (start <= 0) {
    return CalcMessage.fromMsg(const Msg('comp.start'));
  }
  if (g <= -1) {
    return CalcMessage.fromMsg(const Msg('comp.gain'));
  }
  if (nT < 1 || nT > 1000) {
    return CalcMessage.fromMsg(const Msg('comp.periods'));
  }
  final n = nT.toInt();
  var bal = start;
  final curve = <double>[start];
  for (var i = 0; i < n; i++) {
    bal = bal * (1 + g) + add;
    curve.add(bal);
  }
  if (!bal.isFinite) {
    return CalcMessage.fromMsg(const Msg('comp.too_large'));
  }
  final ctx = <String, Object?>{'curve': curve};
  final profit = bal - start - add * n;
  final invested = start + add * n;
  var reach = const Cell('-', Tone.warn);
  final target = v['target'] as double?;
  if (target != null) {
    var b = start;
    var k = 0;
    while (k < 10000 && b < target) {
      b = b * (1 + g) + add;
      k += 1;
    }
    reach = b >= target
        ? Cell('$k', Tone.warn)
        : Cell.fromMsg(const Msg('comp.cell_never'), Tone.warn);
  }
  final dbl = g > 0 ? _fixed(div(math.log(2), math.log(1 + g)), 1) : '-';
  final last = curve[curve.length - 1] - curve[curve.length - 2];
  return CalcCells(
    [
      Cell(fmtMoney(bal), toneFor(profit)),
      Cell(fmtSMoney(profit), toneFor(profit)),
      Cell(
        invested > 0 ? fmtPct(div(profit, invested) * 100) : '-',
        toneFor(profit),
      ),
      Cell('${_fixed(div(bal, start), 2)}x', Tone.acc),
      reach,
      Cell(fmtSMoney(last), toneFor(last)),
      Cell(dbl, Tone.neu),
    ],
    ctx,
  );
}

/// Python `f"{x:.{decimals}f}"` (no thousands separator).
String _fixed(double x, int decimals) => fmtFixed(x, decimals, grouping: false);
