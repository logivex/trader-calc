import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_dca` (reference/trader_calc.py): average entry price.
///
/// Reads no [Settings] and sets no ctx.
CalcOutcome cDca(Map<String, Object?> v, Settings s) {
  final d = direction(v).toDouble();
  var tq = 0.0;
  var tc = 0.0;
  for (var i = 1; i <= 5; i++) {
    final p = v['p$i'] as double?;
    final q = v['q$i'] as double?;
    if (p == null && q == null) {
      continue;
    }
    if (p == null || q == null || p <= 0 || q <= 0) {
      return CalcMessage.fromMsg(Msg('dca.entry_invalid', ['$i']));
    }
    tq += q;
    tc += p * q;
  }
  if (tq == 0) {
    return CalcMessage.fromMsg(const Msg('dca.none'));
  }
  final avg = div(tc, tq);
  final out = <Cell>[
    Cell(fmtNum(avg), Tone.acc),
    Cell(fmtNum(tq), Tone.neu),
    Cell(fmtMoney(tc), Tone.neu),
  ];
  final cur = v['cur'] as double?;
  if (cur == null) {
    return CalcCells([
      ...out,
      const Cell('-', Tone.neu),
      const Cell('-', Tone.neu),
      const Cell('-', Tone.neu),
    ]);
  }
  final pnl = (cur - avg) * tq * d;
  final pnlPct = div(d * (cur - avg), avg) * 100;
  return CalcCells([
    ...out,
    Cell(fmtMoney(cur * tq), Tone.neu),
    Cell(fmtSMoney(pnl), toneFor(pnl)),
    Cell(fmtPct(pnlPct), toneFor(pnl)),
  ]);
}
