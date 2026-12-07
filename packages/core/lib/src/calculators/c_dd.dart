import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_dd` (reference/trader_calc.py): drawdown recovery.
///
/// The `dd` input wins over `peak` / `cur`.
CalcOutcome cDd(Map<String, Object?> v, Settings s) {
  final ddIn = v['dd'] as double?;
  final peak = v['peak'] as double?;
  final cur = v['cur'] as double?;
  final double d;
  if (ddIn != null) {
    d = ddIn;
  } else if (peak != null && cur != null) {
    d = div(peak - cur, peak) * 100;
  } else {
    return CalcMessage.fromMsg(const Msg('dd.need_input'));
  }
  if (d <= 0) {
    return CalcMessage.fromMsg(const Msg('dd.none'));
  }
  if (d >= 100) {
    return CalcMessage.fromMsg(const Msg('dd.total'));
  }
  final ctx = <String, Object?>{'dd': d};
  final gain = div(d, 100 - d) * 100;
  final amt = peak == null ? '-' : fmtMoney(peak * d / 100);
  final Msg verdictMsg;
  if (d < 10) {
    verdictMsg = Msg('dd.small', [_fixed(d, 1), _fixed(gain, 1)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'pos'];
  } else if (d < 30) {
    verdictMsg = Msg('dd.mid', [_fixed(gain, 1)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'warn'];
  } else {
    verdictMsg = Msg('dd.deep', [_fixed(gain, 0)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'neg'];
  }
  return CalcCells(
    [
      Cell('-${_fixed(d, 2)}%', Tone.neg),
      Cell('+${_fixed(gain, 2)}%', Tone.pos),
      Cell(amt, Tone.warn),
      Cell('${_fixed(div(100, 100 - d), 2)}x', Tone.acc),
    ],
    ctx,
    verdictMsg,
  );
}

/// Python `f"{x:.{decimals}f}"` (no thousands separator).
String _fixed(double x, int decimals) => fmtFixed(x, decimals, grouping: false);
