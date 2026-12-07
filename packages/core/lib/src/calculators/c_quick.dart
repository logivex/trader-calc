import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_quick` (reference/trader_calc.py): quick profit / loss.
CalcOutcome cQuick(Map<String, Object?> v, Settings s) {
  final inv = v['inv'] as double;
  if (inv == 0) {
    return CalcMessage.fromMsg(const Msg('quick.inv_zero'));
  }
  final double r;
  final double p;
  final double tot;
  final pctIn = v['pct'] as double?;
  final cur = v['cur'] as double?;
  if (pctIn != null) {
    r = pctIn;
    p = inv * r / 100;
    tot = inv + p;
  } else if (cur != null) {
    tot = cur;
    p = tot - inv;
    r = div(p, inv) * 100;
  } else {
    return CalcMessage.fromMsg(const Msg('quick.need_input'));
  }
  return CalcCells([
    Cell(fmtSMoney(p), toneFor(p)),
    Cell(fmtPct(r), toneFor(r)),
    Cell(fmtMoney(tot), Tone.neu),
  ]);
}
