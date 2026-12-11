/// What the risk / reward, drawdown and liquidation charts draw, worked out
/// from the core's `ctx`. Pure Dart, no widgets.
///
/// Port of the numbers inside Python `draw_rr`, `draw_dd` and `draw_liq`. A
/// `ctx` that is missing, of the wrong shape or not finite gives no data (null
/// or an empty list), never an exception: the chart then shows its empty
/// state.
library;

import 'dart:math' as math;

/// Python `draw_dd`: the reference drawdowns, in percent.
const List<double> ddReferences = [10, 20, 30, 40, 50, 60, 70, 80, 90];

/// Python `draw_dd`: the gain of the longest reference bar (90% drawdown), the
/// bar scale is `sqrt(gain) / sqrt(900)`.
const double ddScaleGain = 900;

/// Python `draw_liq`: the reference leverages.
const List<double> liqReferences = [2, 3, 5, 10, 20, 25, 50, 100];

double? _finite(Object? value) {
  if (value is! num) return null;
  final x = value.toDouble();
  return x.isFinite ? x : null;
}

/// The risk / reward bar: stop, entry and target and the ratio.
class RrBarData {
  const RrBarData({
    required this.rr,
    required this.stop,
    required this.entry,
    required this.target,
  });

  /// Reward divided by risk; infinite when the risk is so small that the
  /// ratio overflows (Python then puts the entry at the left end).
  final double rr;
  final double stop;
  final double entry;
  final double target;

  /// Share of the bar that is risk: `1 / (1 + rr)` (Python `sp`).
  double get riskShare => rr == double.infinity ? 0 : 1 / (1 + rr);

  /// Null unless `ctx` holds `rr` (a number, never NaN, not negative) and
  /// `rrp` = `[sl, en, tp]` (finite numbers).
  static RrBarData? fromCtx(Map<String, Object?> ctx) {
    final rrRaw = ctx['rr'];
    final prices = ctx['rrp'];
    if (rrRaw is! num || prices is! List || prices.length != 3) return null;
    final rr = rrRaw.toDouble();
    if (rr.isNaN || rr < 0) return null;
    final sl = _finite(prices[0]);
    final en = _finite(prices[1]);
    final tp = _finite(prices[2]);
    if (sl == null || en == null || tp == null) return null;
    return RrBarData(rr: rr, stop: sl, entry: en, target: tp);
  }
}

/// One bar of the drawdown chart.
class DdRow {
  const DdRow({
    required this.drawdown,
    required this.gain,
    required this.share,
    required this.you,
  });

  /// Drawdown in percent and the gain that recovers it,
  /// `d / (100 - d) * 100`.
  final double drawdown;
  final double gain;

  /// Bar length from 0 to 1: `sqrt(gain) / sqrt(scale)`.
  final double share;

  /// The row of the user's own drawdown.
  final bool you;
}

/// Rows of the drawdown chart, top down: the user's own drawdown first (only
/// when `ctx['dd']` is a finite number from 0 to 100, exclusive), then the
/// references. Without a result only the references are returned (Python
/// draws them for an empty `ctx` too).
///
/// The scale stays Python's 900% gain; only a drawdown above 90% (Python lets
/// that bar run off the canvas) makes the scale grow, so every bar fits.
List<DdRow> ddRows(Map<String, Object?> ctx) {
  final own = _finite(ctx['dd']);
  final drawdowns = <(double, bool)>[
    if (own != null && own > 0 && own < 100) (own, true),
    for (final d in ddReferences) (d, false),
  ];
  final gains = [for (final (d, _) in drawdowns) d / (100 - d) * 100];
  final top = gains.fold<double>(ddScaleGain, math.max);
  return [
    for (var i = 0; i < drawdowns.length; i++)
      DdRow(
        drawdown: drawdowns[i].$1,
        gain: gains[i],
        share: math.sqrt(gains[i]) / math.sqrt(top),
        you: drawdowns[i].$2,
      ),
  ];
}

/// One bar of the liquidation chart.
class LiqRow {
  const LiqRow({
    required this.leverage,
    required this.distance,
    required this.price,
    required this.share,
    required this.you,
  });

  final double leverage;

  /// Distance from the entry to the liquidation price, in percent.
  final double distance;

  /// Liquidation price at this leverage; can be infinite for an entry near
  /// the largest double.
  final double price;

  /// Bar length from 0 to 1: `sqrt(distance) / top`.
  final double share;

  /// The row of the user's own leverage.
  final bool you;
}

/// Rows of the liquidation chart, by leverage ascending (Python
/// `sorted({2, 3, 5, 10, 20, 25, 50, 100, lev})`), or an empty list unless
/// `ctx['liq']` holds a finite entry, a leverage of at least 1, a
/// maintenance margin and a direction.
List<LiqRow> liqRows(Map<String, Object?> ctx) {
  final raw = ctx['liq'];
  if (raw is! Map) return const [];
  final d = _finite(raw['d']);
  final en = _finite(raw['en']);
  final lev = _finite(raw['lev']);
  final mmr = _finite(raw['mmr']);
  if (d == null || en == null || lev == null || mmr == null || lev < 1) {
    return const [];
  }
  final levs = <double>{...liqReferences, lev}.toList()..sort();
  final margin = mmr / 100;
  // Python: `max(1 / lv - mmr / 100 for lv in levs if 1 / lv > mmr / 100)`.
  var widest = double.negativeInfinity;
  for (final lv in levs) {
    if (1 / lv > margin) widest = math.max(widest, 1 / lv - margin);
  }
  // No leverage above the margin: no bar has a length (Python would raise).
  final top = widest > 0 ? math.sqrt(widest * 100) : 0.0;
  final rows = <LiqRow>[];
  for (final lv in levs) {
    final dist = math.max(1 / lv - margin, 0.0) * 100;
    final share = top > 0 ? math.sqrt(dist) / top : 0.0;
    rows.add(
      LiqRow(
        leverage: lv,
        distance: dist,
        price: en * (1 - d * dist / 100),
        share: share.isFinite ? share.clamp(0.0, 1.0).toDouble() : 0.0,
        you: lv == lev,
      ),
    );
  }
  return rows;
}
