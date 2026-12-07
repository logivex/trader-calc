import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_scale` (reference/trader_calc.py): scale-out plan.
///
/// Reads no [Settings]; a blank (or zero) `fee` input means 0, never `s.fee`.
CalcOutcome cScale(Map<String, Object?> v, Settings s) {
  final d = direction(v).toDouble();
  final en = v['entry'] as double;
  final sl = v['sl'] as double;
  final qty = v['qty'] as double;
  if (en <= 0 || sl <= 0 || qty <= 0) {
    return CalcMessage.fromMsg(const Msg('scale.invalid'));
  }
  if (d * (en - sl) <= 0) {
    return CalcMessage.fromMsg(const Msg('scale.stop_side'));
  }
  // Python `(v["fee"] or 0) / 100`: None and 0 / -0.0 all become int 0.
  final feeIn = v['fee'] as double?;
  final fee = ((feeIn == null || feeIn == 0) ? 0.0 : feeIn) / 100;
  var used = 0;
  var totPct = 0.0;
  var exitVal = 0.0;
  for (var i = 1; i <= 4; i++) {
    final tp = v['t$i'] as double?;
    final pc = v['c$i'] as double?;
    if (tp == null && pc == null) {
      continue;
    }
    if (tp == null || pc == null || tp <= 0 || pc <= 0 || pc > 100) {
      return CalcMessage.fromMsg(Msg('scale.target_invalid', ['$i']));
    }
    if (d * (tp - en) <= 0) {
      return CalcMessage.fromMsg(
        Msg(d > 0 ? 'scale.target_above' : 'scale.target_below', ['$i']),
      );
    }
    used += 1;
    totPct += pc;
    exitVal += tp * qty * pc / 100;
  }
  if (used == 0) {
    return CalcMessage.fromMsg(const Msg('scale.none'));
  }
  if (totPct > 100.0001) {
    return CalcMessage.fromMsg(Msg('scale.over100', [_fixed(totPct, 0)]));
  }
  final closed = qty * totPct / 100;
  final avgExit = div(exitVal, closed);
  final gross = (avgExit - en) * closed * d;
  final fees = fee * (en * closed + exitVal);
  final net = gross - fees;
  final risk = qty * (en - sl).abs();
  final br = div(net, risk);
  final ctx = <String, Object?>{};
  final Msg verdictMsg;
  if (totPct < 99.999) {
    verdictMsg = Msg('scale.open', [_fixed(100 - totPct, 0)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'warn'];
  } else if (br >= 2) {
    verdictMsg = Msg('scale.good', [_fixed(br, 2)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'pos'];
  } else {
    verdictMsg = Msg('scale.weak', [_fixed(br, 2)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'warn'];
  }
  return CalcCells(
    [
      Cell(fmtMoney(risk), Tone.warn),
      Cell(fmtNum(avgExit), Tone.acc),
      Cell('${_fixed(totPct, 1)}%', Tone.neu),
      Cell(fmtSMoney(gross), toneFor(gross)),
      // Python truthiness of a float: only 0.0 is falsy (nan is truthy).
      Cell(fmtMoney(fees), fees != 0 ? Tone.warn : Tone.neu),
      Cell(fmtSMoney(net), toneFor(net)),
      Cell(
        '${fmtFixed(br, 2, grouping: false, showPlus: true)}R',
        toneFor(br),
      ),
      Cell(fmtNum(qty - closed), Tone.neu),
    ],
    ctx,
    verdictMsg,
  );
}

/// Python `f"{x:.{decimals}f}"` (no thousands separator).
String _fixed(double x, int decimals) => fmtFixed(x, decimals, grouping: false);
