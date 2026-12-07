import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Python `FIB` (reference/trader_calc.py): ratio and row label, same order.
/// Labels are the reference's English row captions (`OTE` / `EXT` drive the
/// cell tone).
const List<({double ratio, String label})> fibLevels = [
  (ratio: 0.0, label: '0.0'),
  (ratio: 0.236, label: '0.236'),
  (ratio: 0.382, label: '0.382'),
  (ratio: 0.5, label: '0.5 - EQ'),
  (ratio: 0.618, label: '0.618 - OTE'),
  (ratio: 0.705, label: '0.705 - OTE'),
  (ratio: 0.786, label: '0.786 - OTE'),
  (ratio: 1.0, label: '1.0'),
  (ratio: 1.272, label: '1.272 - EXT'),
  (ratio: 1.618, label: '1.618 - EXT'),
  (ratio: 2.0, label: '2.0 - EXT'),
  (ratio: 2.618, label: '2.618 - EXT'),
];

/// Python `fib_price(hi, lo, up, r)`: flips for the move direction and for
/// ratios above 1 (extensions).
double fibPrice(double hi, double lo, bool up, double r) {
  final rng = hi - lo;
  if (up) {
    return r <= 1 ? hi - r * rng : lo + r * rng;
  }
  return r <= 1 ? lo + r * rng : hi - r * rng;
}

/// Port of `c_fib` (reference/trader_calc.py): Fibonacci levels.
CalcOutcome cFib(Map<String, Object?> v, Settings s) {
  final hi = v['high'] as double;
  final lo = v['low'] as double;
  final rng = hi - lo;
  if (rng <= 0) {
    return CalcMessage.fromMsg(const Msg('fib.high_low'));
  }
  final up = v['side'] == 'Up move';
  final out = <Cell>[];
  for (final (:ratio, :label) in fibLevels) {
    out.add(
      Cell(
        fmtNum(fibPrice(hi, lo, up, ratio)),
        label.contains('OTE')
            ? Tone.warn
            : label.contains('EXT')
                ? Tone.acc
                : Tone.neu,
      ),
    );
  }
  final cur = v['cur'] as double?;
  final ctx = <String, Object?>{
    'fib': <Object?>[hi, lo, up, cur],
  };
  final Msg? verdictMsg;
  if (cur == null) {
    verdictMsg = null;
  } else {
    final ratio = up ? div(hi - cur, rng) : div(cur - lo, rng);
    if (0 <= ratio && ratio <= 1) {
      final ote = 0.618 <= ratio && ratio <= 0.786;
      final shown = fmtFixed(ratio, 3, grouping: false);
      verdictMsg = Msg(ote ? 'fib.at_ote' : 'fib.at', [shown]);
      ctx['verdict'] = <String>[verdictMsg.en, ote ? 'warn' : 'neu'];
    } else {
      verdictMsg = const Msg('fib.outside');
      ctx['verdict'] = <String>[verdictMsg.en, 'neu'];
    }
  }
  return CalcCells(out, ctx, verdictMsg);
}
