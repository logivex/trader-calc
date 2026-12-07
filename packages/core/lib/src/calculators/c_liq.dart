import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_liq` (reference/trader_calc.py): liquidation price.
///
/// A blank `mmr` input falls back to `s.mmr`.
CalcOutcome cLiq(Map<String, Object?> v, Settings s) {
  final d = direction(v);
  final en = v['entry'] as double;
  final lev = v['lev'] as double;
  final mmr = (v['mmr'] as double?) ?? s.mmr;
  if (en <= 0) {
    return CalcMessage.fromMsg(const Msg('liq.entry'));
  }
  if (lev < 1) {
    return CalcMessage.fromMsg(const Msg('liq.lev'));
  }
  // Python `not 0 <= mmr < 100 / lev` (also true for NaN).
  if (!(0 <= mmr && mmr < div(100, lev))) {
    return CalcMessage.fromMsg(const Msg('liq.mmr'));
  }
  final liq = en * (1 - d * (div(1, lev) - mmr / 100));
  final ctx = <String, Object?>{
    'liq': <String, Object?>{'d': d, 'en': en, 'lev': lev, 'mmr': mmr},
  };
  final dist = div((liq - en).abs(), en) * 100;
  final Msg? verdictMsg;
  if (lev >= 50) {
    verdictMsg = Msg('liq.wipe', [fmtG(lev), _fixed(dist, 2)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'neg'];
  } else if (lev >= 20) {
    verdictMsg = Msg('liq.adverse', [_fixed(dist, 2)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'warn'];
  } else {
    verdictMsg = null;
  }
  return CalcCells(
    [
      Cell(fmtNum(liq), Tone.neg),
      Cell(fmtPct(div(liq - en, en) * 100), Tone.neg),
      Cell('${_fixed(div(100, lev), 2)}%', Tone.neu),
      Cell.fromMsg(Msg('liq.cell_of_margin', [_fixed(lev, 2)]), Tone.warn),
    ],
    ctx,
    verdictMsg,
  );
}

/// Python `f"{x:.{decimals}f}"` (no thousands separator).
String _fixed(double x, int decimals) => fmtFixed(x, decimals, grouping: false);
