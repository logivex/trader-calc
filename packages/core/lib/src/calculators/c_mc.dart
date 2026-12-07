import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import '../stats.dart';
import 'calc_support.dart';

/// Port of `c_mc` (reference/trader_calc.py): Monte Carlo simulator.
///
/// Not part of the 13-calculator map in `registry.dart` (the app shows
/// "N of 13"); use [runMonteCarlo], which also turns a raise of the reference
/// into a [CalcRaised]. Reads no [Settings].
CalcOutcome cMc(Map<String, Object?> v, Settings s) {
  final start = v['start'] as double;
  final w = (v['wr'] as double) / 100;
  final rr = v['rr'] as double;
  final risk = (v['risk'] as double) / 100;
  // Python: `n, sims, ddl, seed = int(v["n"]), int(v["sims"]), v["dd"] / 100,
  // int(v["seed"] or 0)`: all conversions run before any validation.
  final nT = _pyInt(v['n'] as double, 0);
  final simsT = _pyInt(v['sims'] as double, 0);
  final dd = v['dd'] as double;
  final ddl = dd / 100;
  final seedT = _pyInt(v['seed'] as double?, 0);
  if (start <= 0 ||
      rr <= 0 ||
      !(0 < w && w < 1) ||
      !(0 < risk && risk < 1) ||
      !(0 < ddl && ddl < 1)) {
    return CalcMessage.fromMsg(const Msg('mc.check'));
  }
  if (!(1 <= nT && nT <= 1000) || !(10 <= simsT && simsT <= 1000) || rr > 100) {
    return CalcMessage.fromMsg(const Msg('mc.range'));
  }
  final n = nT.toInt();
  final sims = simsT.toInt();
  final run = mcRun(start, w, rr, risk, n, sims, seedT);
  final finals = run.finals;
  final mdds = run.mdds;
  if (!finals.every((x) => x.isFinite)) {
    return CalcMessage.fromMsg(const Msg('mc.too_large'));
  }
  finals.sort();
  mdds.sort();
  const ps = [5, 25, 50, 75, 95];
  final sortedCols = [
    for (final c in run.cols) ([...c]..sort()),
  ];
  final ctx = <String, Object?>{
    'mc': <String, Object?>{
      'idxs': run.idxs,
      'start': start,
      'bands': <String, Object?>{
        for (final p in ps)
          '$p': [for (final c in sortedCols) pctl(c, p.toDouble())],
      },
    },
  };
  final prof = finals.where((x) => x > start).length / sims * 100;
  final hit = mdds.where((x) => x >= ddl).length / sims * 100;
  final expR = w * rr - (1 - w);
  final ddLabel = Msg('mc.dd_label', [fmtG(dd)]);
  ctx['labels'] = <String?>[null, null, null, null, ddLabel.en];
  final Msg verdictMsg;
  if (expR <= 0) {
    verdictMsg = Msg('mc.negative', [_signed(expR, 2)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'neg'];
  } else if (hit > 50) {
    verdictMsg = Msg('mc.hit', [fmtG(dd), _fixed(hit, 0)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'warn'];
  } else {
    verdictMsg = Msg('mc.positive', [_signed(expR, 2), _fixed(prof, 0)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'pos'];
  }
  final med = pctl(finals, 50);
  final p5 = pctl(finals, 5);
  final p95 = pctl(finals, 95);
  return CalcCells(
    [
      Cell(fmtMoney(med), toneFor(med - start)),
      Cell(fmtMoney(p5), toneFor(p5 - start)),
      Cell(fmtMoney(p95), toneFor(p95 - start)),
      Cell('${_fixed(prof, 1)}%', Tone.acc),
      Cell('${_fixed(hit, 1)}%', hit > 10 ? Tone.warn : Tone.neu),
      Cell('-${_fixed(pctl(mdds, 50) * 100, 1)}%', Tone.neg),
      Cell('-${_fixed(pctl(mdds, 95) * 100, 1)}%', Tone.neg),
      Cell('${_signed(expR, 2)}R', toneFor(expR)),
    ],
    ctx,
    verdictMsg,
    <Msg?>[null, null, null, null, ddLabel],
  );
}

/// Runs [cMc] like `runCalculator` does for the 13 registered calculators:
/// a raise of the reference becomes a [CalcRaised].
CalcOutcome runMonteCarlo(Map<String, Object?> input, Settings s) {
  try {
    return cMc(input, s);
  } on CalcRaise catch (e) {
    return CalcRaised(e.kind);
  }
}

/// Python `int(x or 0)` as a truncated double (range-checked by the caller
/// before it becomes an int; a seed is passed on as is, `mcRun` routes large
/// ones through BigInt). Blank, 0 and -0.0 give 0; nan / inf raise like
/// `int()` does (ValueError / OverflowError).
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
