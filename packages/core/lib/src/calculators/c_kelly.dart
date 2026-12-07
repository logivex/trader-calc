import 'dart:math' as math;

import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import '../stats.dart';
import 'calc_support.dart';

/// Port of `c_kelly` (reference/trader_calc.py): Kelly criterion and streaks.
///
/// `int(v["streak"] or 5)` / `int(v["n"] or 100)`: a blank OR zero value
/// (also `-0.0`) falls back to 5 / 100 (Python truthiness); `int()` truncates
/// and runs before any validation, so `nan` / `inf` raise first
/// (ValueError / OverflowError). NaN is truthy in Python, so it is NOT a
/// fallback case.
CalcOutcome cKelly(Map<String, Object?> v, Settings s) {
  final w = (v['wr'] as double) / 100;
  final aw = v['aw'] as double;
  final al = v['al'] as double;
  final kT = _pyInt(v['streak'] as double?, 5);
  final nT = _pyInt(v['n'] as double?, 100);
  if (!(0 < w && w < 1)) {
    return CalcMessage.fromMsg(const Msg('kelly.wr'));
  }
  if (aw <= 0 || al <= 0) {
    return CalcMessage.fromMsg(const Msg('kelly.avg'));
  }
  if (!(1 <= kT && kT <= 50) || !(1 <= nT && nT <= 5000)) {
    return CalcMessage.fromMsg(const Msg('kelly.range'));
  }
  final k = kT.toInt();
  final n = nT.toInt();
  final rr = div(aw, al);
  final exp = w * aw - (1 - w) * al;
  final pf = div(w * aw, (1 - w) * al);
  final be = div(100, 1 + rr);
  final kelly = (w - div(1 - w, rr)) * 100;
  final q = 1 - w;
  var longest = 1.0;
  if (n * w > 1) {
    // Python `max(1.0, x)` keeps 1.0 unless x > 1.0 (so NaN gives 1.0).
    final x = div(math.log(n * w), math.log(div(1, q)));
    if (x > 1.0) longest = x;
  }
  Cell ks(double f) => kelly > 0
      ? Cell('${_fixed(f, 1)}%', Tone.acc)
      : Cell.fromMsg(const Msg('kelly.cell_no_edge'), Tone.neg);
  final streakLabel = Msg('kelly.streak_label', ['$k', '$n']);
  final ctx = <String, Object?>{
    'labels': <String?>[...List<String?>.filled(8, null), streakLabel.en],
  };
  final Msg verdictMsg;
  if (exp > 0) {
    verdictMsg = Msg('kelly.edge', [_signed(div(exp, al), 2)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'pos'];
  } else {
    verdictMsg = const Msg('kelly.no_edge_verdict');
    ctx['verdict'] = <String>[verdictMsg.en, 'neg'];
  }
  return CalcCells(
    [
      Cell('1 : ${_fixed(rr, 2)}', Tone.acc),
      Cell(fmtSMoney(exp), toneFor(exp)),
      Cell('${_signed(div(exp, al), 2)}R', toneFor(exp)),
      pf.isInfinite
          ? Cell.fromMsg(const Msg('kelly.cell_inf'), Tone.pos)
          : Cell(_fixed(pf, 2), pf > 1 ? Tone.pos : Tone.neg),
      Cell('${_fixed(be, 1)}%', Tone.warn),
      ks(kelly),
      ks(kelly / 2),
      ks(kelly / 4),
      Cell('${_fixed(pStreak(q, k, n) * 100, 1)}%', Tone.warn),
      Cell.fromMsg(Msg('kelly.cell_longest', [_fixed(longest, 1)]), Tone.neu),
    ],
    ctx,
    verdictMsg,
    <Msg?>[...List<Msg?>.filled(8, null), streakLabel],
  );
}

/// Python `int(x or fallback)` as a truncated double (range-checked by the
/// caller before it becomes an int). Throws like `int()` for nan / inf.
double _pyInt(double? x, int fallback) {
  final y = (x == null || x == 0) ? fallback.toDouble() : x;
  if (y.isNaN) throw const CalcRaise('ValueError');
  if (y.isInfinite) throw const CalcRaise('OverflowError');
  return y.truncateToDouble();
}

/// Python `f"{x:.{decimals}f}"` (no thousands separator).
String _fixed(double x, int decimals) => fmtFixed(x, decimals, grouping: false);

/// Python `f"{x:+.{decimals}f}"` (no thousands separator).
String _signed(double x, int decimals) =>
    fmtFixed(x, decimals, grouping: false, showPlus: true);
