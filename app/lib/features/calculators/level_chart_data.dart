/// What the Fibonacci and pivot charts draw, worked out from the core's `ctx`.
/// Pure Dart, no widgets.
///
/// Port of the numbers inside Python `draw_fib` and `draw_pivot`. A `ctx` that
/// is missing, of the wrong shape or not finite gives no data (null), never an
/// exception: the chart then shows its empty state.
library;

import 'dart:math' as math;

import 'package:trader_core/trader_core.dart';

/// Python `draw_fib`: ratios that get a tick and a ratio label.
const List<double> fibTicks = [0, 0.236, 0.382, 0.5, 0.618, 0.705, 0.786, 1];

/// Python `draw_fib`: ratios that also get a price label (and a stronger
/// tick).
const List<double> fibKeyTicks = [0, 0.382, 0.5, 0.618, 0.786, 1];

/// Python `draw_fib`: the OTE zone runs from 0.618 to 0.786.
const double fibOteFrom = 0.618;
const double fibOteTo = 0.786;

/// Python `draw_fib`: the zone caption is centred at 0.702 (not at the exact
/// middle of the zone).
const double fibOteCaptionAt = 0.702;

/// Python `draw_fib`: the current price marker is held between these ratios.
const double fibNowMin = -0.05;
const double fibNowMax = 1.05;

double? _finite(Object? value) {
  if (value is! num) return null;
  final x = value.toDouble();
  return x.isFinite ? x : null;
}

/// The Fibonacci bar: swing high and low, direction and optional price.
class FibChartData {
  const FibChartData({
    required this.high,
    required this.low,
    required this.up,
    this.current,
  });

  final double high;
  final double low;

  /// Up move: the bar starts at the swing high (ratio 0) and ends at the swing
  /// low (ratio 1); a down move is the other way round.
  final bool up;

  /// The current price, or null.
  final double? current;

  /// Core `fibPrice` for the ratio.
  double price(double ratio) => fibPrice(high, low, up, ratio);

  /// Where the current price sits on the bar: Python
  /// `max(-0.05, min(1.05, r))`. Null without a current price.
  double? get nowRatio {
    final cur = current;
    if (cur == null) return null;
    final rng = high - low;
    final r = up ? (high - cur) / rng : (cur - low) / rng;
    if (r.isNaN) return null;
    return r.clamp(fibNowMin, fibNowMax).toDouble();
  }

  /// Null unless `ctx['fib']` is `[high, low, up, cur]` with finite numbers,
  /// a bool and a finite number or null, and `high` above `low`.
  static FibChartData? fromCtx(Map<String, Object?> ctx) {
    final raw = ctx['fib'];
    if (raw is! List || raw.length != 4) return null;
    final hi = _finite(raw[0]);
    final lo = _finite(raw[1]);
    final up = raw[2];
    if (hi == null || lo == null || up is! bool) return null;
    final rng = hi - lo;
    if (!rng.isFinite || rng <= 0) return null;
    final cur = raw[3];
    if (cur != null && _finite(cur) == null) return null;
    return FibChartData(
      high: hi,
      low: lo,
      up: up,
      current: _finite(cur),
    );
  }
}

/// One line of the pivot ladder.
class PivotLevel {
  const PivotLevel({
    required this.name,
    required this.price,
    required this.share,
  });

  /// `R3`, `R2`, `R1`, `PP`, `S1`, `S2` or `S3` (the core's own captions).
  final String name;
  final double price;

  /// Height on the ladder from 0 (lowest price) to 1 (highest):
  /// `(price - bot) / span`.
  final double share;

  /// Python draws `PP` heavier (and dashed).
  bool get isPivot => name == 'PP';
}

/// The pivot ladder, in the core's order (R3 first).
class PivotChartData {
  const PivotChartData(this.levels);

  final List<PivotLevel> levels;

  /// Null unless `ctx['piv']` is a non-empty list of `[name, price, tone]`
  /// with a string name and a finite price. The tone is not read: the screen
  /// colours by docs/DESIGN.md, not by the core's constant tones.
  static PivotChartData? fromCtx(Map<String, Object?> ctx) {
    final raw = ctx['piv'];
    if (raw is! List || raw.isEmpty) return null;
    final names = <String>[];
    final prices = <double>[];
    for (final entry in raw) {
      if (entry is! List || entry.length < 2) return null;
      final name = entry[0];
      final price = _finite(entry[1]);
      if (name is! String || price == null) return null;
      names.add(name);
      prices.add(price);
    }
    final top = prices.reduce(math.max);
    final bot = prices.reduce(math.min);
    // Python: `span = (top - bot) or 1`.
    final diff = top - bot;
    final span = diff == 0 || !diff.isFinite ? 1.0 : diff;
    return PivotChartData([
      for (var i = 0; i < names.length; i++)
        PivotLevel(
          name: names[i],
          price: prices[i],
          share: ((prices[i] - bot) / span).clamp(0.0, 1.0).toDouble(),
        ),
    ]);
  }
}

/// One label of a [stackLabels] result.
class LabelSlot {
  const LabelSlot({required this.left, required this.row});

  /// Left edge, from 0 to the room minus the label width.
  final double left;

  /// 0 is the row next to the bar; a label that would touch another one in
  /// its row goes to the next row.
  final int row;
}

/// Puts labels centred on [centers] (ascending) in as few rows as it takes
/// for none to touch another one; each keeps at least [gap] from its
/// neighbour. A label stays inside `0..room`, so near an end it is no longer
/// centred on its mark. [widths] is the width of each label.
List<LabelSlot> stackLabels({
  required List<double> centers,
  required List<double> widths,
  required double room,
  required double gap,
}) {
  assert(centers.length == widths.length);
  final ends = <double>[];
  final slots = <LabelSlot>[];
  for (var i = 0; i < centers.length; i++) {
    final w = widths[i];
    final left =
        (centers[i] - w / 2).clamp(0.0, math.max(0.0, room - w)).toDouble();
    var row = 0;
    while (row < ends.length && ends[row] + gap > left) {
      row++;
    }
    if (row == ends.length) ends.add(double.negativeInfinity);
    ends[row] = left + w;
    slots.add(LabelSlot(left: left, row: row));
  }
  return slots;
}

/// Moves labels of height [height] apart vertically so none overlaps another,
/// keeping their order and staying between [min] and [max] (label centres).
/// Returns the new centres in the order of [centers]. Labels that already
/// have room stay where they are.
List<double> spreadLabels(
  List<double> centers, {
  required double height,
  required double min,
  required double max,
}) {
  final order = List<int>.generate(centers.length, (i) => i)
    ..sort((a, b) {
      final c = centers[a].compareTo(centers[b]);
      return c != 0 ? c : a.compareTo(b);
    });
  final placed = <double>[for (final i in order) centers[i]];
  // Top to bottom: push down what touches the label above.
  for (var k = 0; k < placed.length; k++) {
    final floor = k == 0 ? min : placed[k - 1] + height;
    if (placed[k] < floor) placed[k] = floor;
  }
  // Bottom to top: what ran past the end moves back up.
  for (var k = placed.length - 1; k >= 0; k--) {
    final ceil = k == placed.length - 1 ? max : placed[k + 1] - height;
    if (placed[k] > ceil) placed[k] = ceil;
  }
  final result = List<double>.filled(centers.length, 0);
  for (var k = 0; k < order.length; k++) {
    result[order[k]] = placed[k];
  }
  return result;
}
