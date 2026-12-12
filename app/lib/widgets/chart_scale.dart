/// Geometry of the line charts: the port of the Python `Plot` helper, the
/// hover rule of `hover_chart` and the number texts. No widgets here.
///
/// The coordinates are physical: x grows to the right in every language,
/// because chart axes never mirror (docs/DESIGN.md section 10).
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:trader_core/trader_core.dart';

import 'number_parts.dart';

/// Display form of a core number on a chart (docs/DESIGN.md section 4): a true
/// minus, and no sign on zero.
String chartNumber(String text) =>
    NumberParts.tryParse(text)?.display ?? plainDisplay(text);

class ChartScale {
  ChartScale({
    required this.size,
    required double min,
    required double max,
    required int count,
    this.left = marginLeft,
    this.right = marginRight,
  })  : count = math.max(count, 2),
        _domain = _padded(min, max);

  /// Margins around the plot area (Python `Plot(l=70, r=20, t=18, b=28)`).
  /// The left one grows when a tick label needs more room.
  static const double marginLeft = 70;
  static const double marginRight = 20;
  static const double marginTop = 18;
  static const double marginBottom = 28;

  /// Number of horizontal gridlines, each with a tick label.
  static const int rows = 4;

  /// Space between the hovered point and its readout.
  static const double readoutGap = 8;

  /// The readout is never centred higher than this.
  static const double readoutMinY = 34;

  final Size size;
  final int count;
  final double left;

  /// [marginRight], or more when end labels stand beside the plot.
  final double right;

  /// The value range with a 6% pad on both sides.
  final (double, double) _domain;

  static (double, double) _padded(double min, double max) {
    var lo = min;
    var hi = max;
    if (hi - lo < 1e-12) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.06;
    return (lo - pad, hi + pad);
  }

  double get lo => _domain.$1;
  double get hi => _domain.$2;
  double get span => hi - lo;

  Rect get plot => Rect.fromLTRB(
        left,
        marginTop,
        size.width - right,
        size.height - marginBottom,
      );

  /// Python `Plot.ok`: too small a canvas draws nothing.
  bool get fits => size.width > 140 && size.height > 90 && plot.width > 0;

  double x(int i) => left + plot.width * i / (count - 1);

  /// A range that doubles cannot hold (huge equal or infinite values) puts
  /// every point in the middle instead of producing NaN.
  double y(double value) {
    final share = span > 0 && span.isFinite ? (value - lo) / span : 0.5;
    return marginTop + plot.height * (1 - share);
  }

  /// Value of gridline [k], counted from the top.
  double gridValue(int k) => hi - span * k / (rows - 1);

  double gridY(int k) => marginTop + plot.height * k / (rows - 1);

  /// Tick labels from the top down (core `fmtAxis`, Python `ax`).
  List<String> tickLabels() => [
        for (var k = 0; k < rows; k++) chartNumber(fmtAxis(gridValue(k))),
      ];

  /// Index of the point nearest to [dx]; the first one wins a tie, like the
  /// Python `min` in `hover_chart`.
  int nearest(double dx, int length) {
    var best = 0;
    for (var i = 1; i < length; i++) {
      if ((x(i) - dx).abs() < (x(best) - dx).abs()) best = i;
    }
    return best;
  }

  /// Centres of three end labels of height [height], given in their order from
  /// the top: the middle one stays at its value and the outer two move away
  /// until none overlaps. All three stay inside [chartHeight].
  static (double, double, double) endLabelCenters(
    double top,
    double middle,
    double bottom, {
    required double height,
    required double chartHeight,
  }) {
    final mid = math.max(
      height * 1.5,
      math.min(middle, chartHeight - height * 1.5),
    );
    return (
      math.max(height / 2, math.min(top, mid - height)),
      mid,
      math.min(chartHeight - height / 2, math.max(bottom, mid + height)),
    );
  }

  /// Top-left corner of the hover readout: after the point in the first 60% of
  /// the chart and before it further right, kept inside the chart.
  static Offset readoutOffset(Offset point, Size chart, Size readout) {
    final after = point.dx < chart.width * 0.6;
    final dx =
        after ? point.dx + readoutGap : point.dx - readoutGap - readout.width;
    final dy = math.max(point.dy, readoutMinY) - readout.height / 2;
    return Offset(
      dx.clamp(0.0, math.max(0.0, chart.width - readout.width)),
      dy.clamp(0.0, math.max(0.0, chart.height - readout.height)),
    );
  }
}
