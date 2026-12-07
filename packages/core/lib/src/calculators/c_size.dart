import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_size` (reference/trader_calc.py): position size from risk.
///
/// Reads only `s.mmr`; a blank (or zero) `fee` input means 0, never `s.fee`.
CalcOutcome cSize(Map<String, Object?> v, Settings s) {
  final d = direction(v).toDouble();
  final bal = v['bal'] as double;
  final rk = v['risk'] as double;
  final en = v['entry'] as double;
  final sl = v['sl'] as double;
  final lev = v['lev'] as double;
  if (bal <= 0 || rk <= 0 || en <= 0 || sl <= 0 || lev < 1) {
    return CalcMessage.fromMsg(const Msg('size.invalid'));
  }
  if (d * (en - sl) <= 0) {
    return CalcMessage.fromMsg(const Msg('size.stop_side'));
  }
  // Python `(v["fee"] or 0) / 100`: None and 0 / -0.0 all become int 0.
  final feeIn = v['fee'] as double?;
  final fee = ((feeIn == null || feeIn == 0) ? 0.0 : feeIn) / 100;
  final riskAmt = bal * rk / 100;
  final dist = div((en - sl).abs(), en);
  final notional = div(riskAmt, dist + 2 * fee);
  final margin = div(notional, lev);
  final liq = en * (1 - d * (div(1, lev) - s.mmr / 100));
  final safe = d * (sl - liq) > 0;
  final mp = div(margin, bal) * 100;
  final tp2 = en + d * 2 * (en - sl).abs();
  final ctx = <String, Object?>{};
  final Msg verdictMsg;
  if (!safe) {
    verdictMsg = const Msg('size.liq_first');
    ctx['verdict'] = <String>[verdictMsg.en, 'neg'];
  } else if (mp > 100) {
    verdictMsg = Msg('size.margin_over', [_fixed(mp, 0)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'warn'];
  } else {
    verdictMsg = const Msg('size.stop_first');
    ctx['verdict'] = <String>[verdictMsg.en, 'pos'];
  }
  return CalcCells(
    [
      Cell(fmtMoney(riskAmt), Tone.warn),
      Cell('${_fixed(dist * 100, 2)}%', Tone.neu),
      Cell(fmtNum(div(notional, en)), Tone.acc),
      Cell(fmtMoney(notional), Tone.neu),
      Cell(fmtMoney(margin), Tone.neu),
      Cell('${_fixed(mp, 1)}%', mp > 100 ? Tone.neg : Tone.neu),
      Cell('${_fixed(div(notional, bal), 2)}x', Tone.neu),
      Cell(fmtNum(liq), Tone.neg),
      safe
          ? Cell.fromMsg(const Msg('size.cell_safe'), Tone.pos)
          : Cell.fromMsg(const Msg('size.cell_liq_first'), Tone.neg),
      Cell(fmtNum(tp2), Tone.pos),
    ],
    ctx,
    verdictMsg,
  );
}

/// Python `f"{x:.{decimals}f}"` (no thousands separator).
String _fixed(double x, int decimals) => fmtFixed(x, decimals, grouping: false);
