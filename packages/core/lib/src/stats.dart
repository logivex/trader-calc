/// Statistics helpers (`golden/stats.json`, `golden/mc.json`).
///
/// Ported: `pctl`, `pStreak`, `tradeResult`, `journalStats`, `pySum`, `mcRun`.
library;

import 'format.dart' show pyRound;
import 'mt19937.dart';

/// Python `sum()` over floats (CPython >= 3.12): Neumaier compensated
/// summation, starting from `0.0`. A plain loop differs in the last digits and
/// breaks `pStreak` golden cases (e.g. `1 - sum(dp)` of about 1e-9).
double pySum(Iterable<double> values) {
  var f = 0.0;
  var c = 0.0;
  for (final x in values) {
    final t = f + x;
    if (f.abs() >= x.abs()) {
      c += (f - t) + x;
    } else {
      c += (x - t) + f;
    }
    f = t;
  }
  // Do not let the compensation turn an infinite sum into NaN.
  if (c != 0 && c.isFinite) f += c;
  return f;
}

/// `list[i]` with Python's negative indexing (`IndexError` -> [RangeError]).
double _at(List<double> list, int i) {
  final j = i < 0 ? i + list.length : i;
  if (j < 0 || j >= list.length) throw RangeError.index(i, list);
  return list[j];
}

/// Linear-interpolated percentile of an ascending list, `0.0` if empty.
///
/// Port of `pctl`: `k = (n - 1) * p / 100`, `f = floor(k)`,
/// `c = min(f + 1, n - 1)`. Callers pass `p` in 0..100; outside that range the
/// reference indexes with Python's negative / out-of-range rules, which
/// [_at] reproduces.
double pctl(List<double> sortedValues, double p) {
  if (sortedValues.isEmpty) return 0.0;
  final k = (sortedValues.length - 1) * p / 100;
  final f = k.floor();
  final c = f + 1 < sortedValues.length - 1 ? f + 1 : sortedValues.length - 1;
  final lo = _at(sortedValues, f);
  return lo + (_at(sortedValues, c) - lo) * (k - f);
}

/// Probability of at least one run of [k] losses (loss probability [q]) within
/// [n] trades (`p_streak`).
double pStreak(double q, int k, int n) {
  // [1.0] + [0.0] * (k - 1)  (a negative multiplier gives an empty list)
  var dp = <double>[1.0, ...List<double>.filled(k > 1 ? k - 1 : 0, 0.0)];
  for (var i = 0; i < n; i++) {
    final nd = List<double>.filled(k > 0 ? k : 0, 0.0);
    nd[0] = pySum(dp) * (1 - q); // RangeError for k < 1, like IndexError
    for (var j = 0; j < k - 1; j++) {
      nd[j + 1] = dp[j] * q;
    }
    dp = nd;
  }
  return 1 - pySum(dp);
}

/// `trade_result`: net PnL after fees and the R multiple.
///
/// `pnl = (ex - en) * qty * d - fee/100 * qty * (en + ex)` with `d = 1` for
/// `"Long"` and `-1` for anything else; `r = pnl / risk`, `null` when [risk]
/// is null or zero.
({double pnl, double? r}) tradeResult(
  String side,
  double en,
  double ex,
  double qty,
  double feePct, {
  double? risk,
}) {
  final d = side == 'Long' ? 1.0 : -1.0;
  final fee = feePct / 100;
  final pnl = (ex - en) * qty * d - fee * qty * (en + ex);
  return (pnl: pnl, r: (risk != null && risk != 0) ? pnl / risk : null);
}

/// The two fields of a journal trade that the statistics read.
class Trade {
  const Trade({required this.pnl, this.r});

  /// Net result of the trade in money.
  final double pnl;

  /// R multiple, `null` when the trade has no risk amount.
  final double? r;
}

/// Result of [journalStats] (the reference's dict, same names).
class JournalStats {
  const JournalStats({
    required this.n,
    required this.wins,
    required this.losses,
    required this.wr,
    required this.net,
    required this.pf,
    required this.avgWin,
    required this.avgLoss,
    required this.exp,
    required this.avgR,
    required this.best,
    required this.worst,
    required this.mdd,
    required this.eq,
    required this.streak,
  });

  final int n;
  final int wins;
  final int losses;

  /// Win rate in percent.
  final double wr;
  final double net;

  /// Profit factor: `Infinity` with wins but no losses, `0.0` with neither.
  final double pf;
  final double avgWin;
  final double avgLoss;

  /// Expectancy per trade (`net / n`).
  final double exp;

  /// Mean R over the trades that have one, `null` if none does.
  final double? avgR;
  final double best;
  final double worst;

  /// Maximum drawdown in absolute money (not percent).
  final double mdd;

  /// Equity curve starting at `0.0` (`n + 1` points).
  final List<double> eq;

  /// Signed length of the latest same-sign run; a zero-PnL trade ends it.
  final int streak;
}

/// `journal_stats`; `null` for an empty journal.
JournalStats? journalStats(List<Trade> trades) {
  if (trades.isEmpty) return null;
  final pnls = [for (final t in trades) t.pnl];
  final wins = [
    for (final p in pnls)
      if (p > 0) p
  ];
  final losses = [
    for (final p in pnls)
      if (p < 0) p
  ];
  final gw = pySum(wins);
  final gl = -pySum(losses);
  final eq = <double>[0.0];
  var peak = 0.0;
  var mdd = 0.0;
  for (final p in pnls) {
    eq.add(eq.last + p);
    if (eq.last > peak) peak = eq.last; // max(peak, eq[-1])
    if (peak - eq.last > mdd) mdd = peak - eq.last; // max(mdd, ...)
  }
  final rs = [
    for (final t in trades)
      if (t.r != null) t.r!
  ];
  var streak = 0;
  for (var i = pnls.length - 1; i >= 0; i--) {
    final p = pnls[i];
    final s = p > 0 ? 1 : (p < 0 ? -1 : 0);
    if (s == 0 || (streak != 0 && (streak > 0) != (s > 0))) break;
    streak += s;
  }
  var best = pnls.first;
  var worst = pnls.first;
  for (final p in pnls) {
    if (p > best) best = p;
    if (p < worst) worst = p;
  }
  final net = pySum(pnls);
  return JournalStats(
    n: pnls.length,
    wins: wins.length,
    losses: losses.length,
    wr: wins.length / pnls.length * 100,
    net: net,
    pf: gl > 0 ? gw / gl : (gw > 0 ? double.infinity : 0.0),
    avgWin: wins.isNotEmpty ? gw / wins.length : 0.0,
    avgLoss: losses.isNotEmpty ? gl / losses.length : 0.0,
    exp: pySum(pnls) / pnls.length,
    avgR: rs.isNotEmpty ? pySum(rs) / rs.length : null,
    best: best,
    worst: worst,
    mdd: mdd,
    eq: eq,
    streak: streak,
  );
}

/// Monte Carlo of compounding R-based trades (`mc_run`).
///
/// Returns the sampled trade indices, one column of balances per sampled
/// index (`cols[0]` is [start] for every simulation), the final balance and
/// the maximum relative drawdown of each simulation.
///
/// * `k = min(n, 60)`, `idxs = sorted({round(i * n / k) for i in 0..k})` with
///   Python's banker's `round` (`n = 90`, `k = 60` hits exact `.5` ties).
/// * Exactly `sims * n` random numbers are drawn in order; `rand() < w` is a
///   win. The balance is updated with `b += b * gain` / `b -= b * loss`
///   (not `b * (1 + gain)`, which rounds differently).
/// * [seed] is a `num`: the reference does `int(seed)` and seeds beyond 2^63
///   arrive as doubles (see `MersenneTwister.keyFromSeed`).
/// * `n < 1` throws [ArgumentError] (the reference divides by `k = 0` or has
///   no columns); `c_mc` validates `1 <= n <= 1000` first.
({
  List<int> idxs,
  List<List<double>> cols,
  List<double> finals,
  List<double> mdds,
}) mcRun(
  double start,
  double w,
  double rr,
  double risk,
  int n,
  int sims,
  num seed,
) {
  if (n < 1) throw ArgumentError.value(n, 'n', 'must be >= 1');
  final rnd = MersenneTwister.fromKey(MersenneTwister.keyFromSeed(seed));
  final k = n < 60 ? n : 60;
  final idxs = <int>{
    for (var i = 0; i <= k; i++) pyRound(i * n / k).toInt(),
  }.toList()
    ..sort();
  final col = {for (var j = 0; j < idxs.length; j++) idxs[j]: j};
  final cols = List.generate(idxs.length, (_) => <double>[]);
  final finals = <double>[];
  final mdds = <double>[];
  final gain = risk * rr;
  final loss = risk;
  for (var s = 0; s < sims; s++) {
    var b = start;
    var peak = start;
    var mdd = 0.0;
    cols[0].add(start);
    for (var t = 1; t <= n; t++) {
      if (rnd.nextDouble() < w) {
        b += b * gain;
      } else {
        b -= b * loss;
      }
      if (b > peak) {
        peak = b;
      } else {
        final dd = 1 - b / peak;
        if (dd > mdd) mdd = dd;
      }
      final j = col[t];
      if (j != null) cols[j].add(b);
    }
    finals.add(b);
    mdds.add(mdd);
  }
  return (idxs: idxs, cols: cols, finals: finals, mdds: mdds);
}
