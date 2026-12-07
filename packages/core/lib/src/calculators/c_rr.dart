import '../format.dart';
import '../messages.dart';
import '../outcome.dart';
import '../settings.dart';
import 'calc_support.dart';

/// Port of `c_rr` (reference/trader_calc.py): risk / reward.
CalcOutcome cRr(Map<String, Object?> v, Settings s) {
  final d = direction(v).toDouble();
  final en = v['entry'] as double;
  final sl = v['sl'] as double;
  final tp = v['tp'] as double;
  if (en <= 0 || sl <= 0 || tp <= 0) {
    return CalcMessage.fromMsg(const Msg('rr.invalid'));
  }
  if (d * (en - sl) <= 0 || d * (tp - en) <= 0) {
    return CalcMessage.fromMsg(const Msg('rr.order'));
  }
  final riskP = div((en - sl).abs(), en) * 100;
  final rewP = div((tp - en).abs(), en) * 100;
  final rr = div(rewP, riskP);
  final be = div(100, 1 + rr);
  final ctx = <String, Object?>{
    'rr': rr,
    'rrp': <double>[sl, en, tp],
  };
  var ev = '-';
  var evt = Tone.neu;
  final wr = v['wr'] as double?;
  if (wr != null) {
    final e = wr / 100 * rr - (1 - wr / 100);
    ev = '${fmtFixed(e, 2, grouping: false, showPlus: true)}R';
    evt = toneFor(e);
  }
  final risk = v['risk'] as double?;
  final gain = risk == null ? '-' : fmtMoney(risk * rr);
  final beText = fmtFixed(be, 0, grouping: false);
  final Msg verdictMsg;
  final String verdictTone;
  if (rr < 1) {
    verdictMsg = Msg('rr.lt1', [beText]);
    verdictTone = 'neg';
  } else if (rr < 2) {
    verdictMsg = Msg('rr.lt2', [beText]);
    verdictTone = 'warn';
  } else {
    verdictMsg = Msg('rr.good', [beText]);
    verdictTone = 'pos';
  }
  ctx['verdict'] = <String>[verdictMsg.en, verdictTone];
  return CalcCells(
    [
      Cell('1 : ${fmtFixed(rr, 2, grouping: false)}', Tone.acc),
      Cell('-${fmtFixed(riskP, 2, grouping: false)}%', Tone.neg),
      Cell('+${fmtFixed(rewP, 2, grouping: false)}%', Tone.pos),
      Cell('${fmtFixed(be, 1, grouping: false)}%', Tone.warn),
      Cell(ev, evt),
      Cell(gain, gain != '-' ? Tone.pos : Tone.neu),
    ],
    ctx,
    verdictMsg,
  );
}
