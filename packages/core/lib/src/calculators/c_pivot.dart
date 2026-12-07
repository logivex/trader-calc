import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';

/// Port of `c_pivot` (reference/trader_calc.py): pivot points.
///
/// `ctx.piv` is ordered R3, R2, R1, PP, S1, S2, S3; the result CELLS are
/// ordered R3, S3, R2, S2, R1, S1, PP, Range.
CalcOutcome cPivot(Map<String, Object?> v, Settings s) {
  final hi = v['high'] as double;
  final lo = v['low'] as double;
  final cl = v['close'] as double;
  final m = v['method'];
  final rng = hi - lo;
  if (rng <= 0) {
    return CalcMessage.fromMsg(const Msg('pivot.high_low'));
  }
  final pp = m == 'Woodie' ? (hi + lo + 2 * cl) / 4 : (hi + lo + cl) / 3;
  final double r1, r2, r3, s1, s2, s3;
  if (m == 'Classic' || m == 'Woodie') {
    r1 = 2 * pp - lo;
    s1 = 2 * pp - hi;
    r2 = pp + rng;
    s2 = pp - rng;
    r3 = hi + 2 * (pp - lo);
    s3 = lo - 2 * (hi - pp);
  } else if (m == 'Fibonacci') {
    r1 = pp + 0.382 * rng;
    r2 = pp + 0.618 * rng;
    r3 = pp + rng;
    s1 = pp - 0.382 * rng;
    s2 = pp - 0.618 * rng;
    s3 = pp - rng;
  } else {
    // Camarilla
    final k = 1.1 * rng;
    r1 = cl + k / 12;
    r2 = cl + k / 6;
    r3 = cl + k / 4;
    s1 = cl - k / 12;
    s2 = cl - k / 6;
    s3 = cl - k / 4;
  }
  final ctx = <String, Object?>{
    'piv': <Object?>[
      <Object?>['R3', r3, 'pos'],
      <Object?>['R2', r2, 'pos'],
      <Object?>['R1', r1, 'pos'],
      <Object?>['PP', pp, 'acc'],
      <Object?>['S1', s1, 'neg'],
      <Object?>['S2', s2, 'neg'],
      <Object?>['S3', s3, 'neg'],
    ],
  };
  return CalcCells(
    [
      Cell(fmtNum(r3), Tone.pos),
      Cell(fmtNum(s3), Tone.neg),
      Cell(fmtNum(r2), Tone.pos),
      Cell(fmtNum(s2), Tone.neg),
      Cell(fmtNum(r1), Tone.pos),
      Cell(fmtNum(s1), Tone.neg),
      Cell(fmtNum(pp), Tone.acc),
      Cell(fmtNum(rng), Tone.neu),
    ],
    ctx,
  );
}
