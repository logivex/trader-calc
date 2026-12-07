import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_pnl` (reference/trader_calc.py): futures PnL.
///
/// Reads only `s.mmr`; a blank (or zero) `fee` input means 0, never
/// `s.fee` (the app layer applies that as an input default).
CalcOutcome cPnl(Map<String, Object?> v, Settings s) {
  final d = direction(v).toDouble();
  final m = v['margin'] as double;
  final lev = v['lev'] as double;
  final en = v['entry'] as double;
  final ex = v['exit'] as double;
  if (m <= 0 || en <= 0 || ex <= 0 || lev < 1) {
    return CalcMessage.fromMsg(const Msg('pnl.invalid'));
  }
  // Python `(v["fee"] or 0) / 100`: None and 0 / -0.0 all become int 0.
  final feeIn = v['fee'] as double?;
  final fee = ((feeIn == null || feeIn == 0) ? 0.0 : feeIn) / 100;
  final notional = m * lev;
  final qty = div(notional, en);
  final gross = (ex - en) * qty * d;
  final fees = notional * fee + qty * ex * fee;
  final net = gross - fees;
  final move = div(d * (ex - en), en) * 100;
  final be = div(en * (1 + d * fee), 1 - d * fee);
  final liq = en * (1 - d * (div(1, lev) - s.mmr / 100));
  final ctx = <String, Object?>{};
  Msg? verdictMsg;
  if (d * (ex - liq) <= 0) {
    verdictMsg = const Msg('pnl.beyond_liq');
    ctx['verdict'] = <String>[verdictMsg.en, 'neg'];
  } else if (net > 0) {
    verdictMsg = Msg('pnl.profit', [fmtMoney(net), fmtMoney(m)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'pos'];
  } else if (net < 0) {
    verdictMsg = Msg('pnl.loss', [fmtMoney(-net), fmtMoney(m)]);
    ctx['verdict'] = <String>[verdictMsg.en, 'neg'];
  }
  final netTone = toneFor(net);
  return CalcCells(
    [
      Cell(fmtPct(move), toneFor(move)),
      Cell(fmtNum(qty), Tone.neu),
      Cell(fmtMoney(notional), Tone.neu),
      Cell(fmtSMoney(gross), toneFor(gross)),
      Cell(fmtMoney(fees), fees != 0 ? Tone.warn : Tone.neu),
      Cell(fmtSMoney(net), netTone),
      Cell(fmtPct(div(net, m) * 100), netTone),
      Cell(fmtMoney(m + net), netTone),
      Cell(fmtNum(be), Tone.warn),
      Cell(fmtNum(liq), Tone.neg),
    ],
    ctx,
    verdictMsg,
  );
}
