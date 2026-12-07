import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_fund` (reference/trader_calc.py): funding cost.
///
/// Signs are inverted for display (`-pay`, `-total`, `-apr`): `-0.0` prints
/// `-0.00` with tone `neu`, exactly like Python.
CalcOutcome cFund(Map<String, Object?> v, Settings s) {
  final d = direction(v).toDouble();
  final nv = v['notional'] as double;
  final rate = v['rate'] as double;
  final hrs = v['hours'] as double;
  final days = v['days'] as double;
  if (nv <= 0 || hrs <= 0 || days <= 0) {
    return CalcMessage.fromMsg(const Msg('fund.invalid'));
  }
  final n = div(days * 24, hrs);
  final pay = d * nv * rate / 100; // positive = you pay each interval
  final total = pay * n;
  final apr = d * rate * div(24, hrs) * 365;
  final mg = v['margin'] as double?;
  final ctx = <String, Object?>{};
  final Msg? verdictMsg;
  if (total > 0) {
    verdictMsg =
        Msg('fund.cost', [fmtMoney(total), _fixed(div(total, nv) * 100, 3)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'warn'];
  } else if (total < 0) {
    verdictMsg = Msg('fund.pays', [fmtMoney(-total)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'pos'];
  } else {
    verdictMsg = null;
  }
  final cover = total > 0 ? '${_fixed(div(total, nv) * 100, 3)}%' : '-';
  // Python `mg and mg > 0`: None and 0 give "-"; so does a negative margin.
  final hasMargin = mg != null && mg > 0;
  return CalcCells(
    [
      Cell(_fixed(n, 1), Tone.neu),
      Cell(fmtSMoney(-pay), toneFor(-pay)),
      Cell(fmtSMoney(-total), toneFor(-total)),
      Cell(fmtPct(-apr), toneFor(-apr)),
      Cell(fmtPct(div(-total, nv) * 100), toneFor(-total)),
      Cell(
        hasMargin ? fmtPct(div(-total, mg) * 100) : '-',
        hasMargin ? toneFor(-total) : Tone.neu,
      ),
      Cell(cover, total > 0 ? Tone.warn : Tone.neu),
    ],
    ctx,
    verdictMsg,
  );
}

/// Python `f"{x:.{decimals}f}"` (no thousands separator).
String _fixed(double x, int decimals) => fmtFixed(x, decimals, grouping: false);
