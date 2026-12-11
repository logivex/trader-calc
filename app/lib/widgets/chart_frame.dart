import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'chart_scale.dart';

/// The series of a [ChartFrame] and the texts that belong to it. The texts are
/// already localised by the caller.
class ChartData {
  const ChartData({
    required this.values,
    required this.startLabel,
    required this.endLabel,
    required this.readout,
  });

  /// One value per step, drawn left to right.
  final List<double> values;

  /// Under the first and the last point.
  final String startLabel;
  final String endLabel;

  /// Text of the hover readout for the point at `index`.
  final String Function(int index) readout;
}

/// ChartFrame of docs/DESIGN.md section 6: a caption title, hairline axes and
/// gridlines, tick labels, the primary series and a crosshair readout on hover
/// (on touch: tap or drag sideways; a tap outside removes it).
///
/// Without [data] (or with fewer than two values) the frame stays and
/// [emptyText] is shown in it. The plot is never mirrored in RTL.
class ChartFrame extends StatefulWidget {
  const ChartFrame({
    super.key,
    required this.title,
    required this.emptyText,
    this.data,
  });

  static const plotKey = ValueKey<String>('chart-plot');
  static const readoutKey = ValueKey<String>('chart-readout');

  final String title;
  final String emptyText;
  final ChartData? data;

  @override
  State<ChartFrame> createState() => _ChartFrameState();
}

class _ChartFrameState extends State<ChartFrame> {
  /// Index of the hovered point.
  int? _hover;

  @override
  void didUpdateWidget(ChartFrame old) {
    super.didUpdateWidget(old);
    // New numbers: the old readout would be stale.
    if (!listEquals(old.data?.values, widget.data?.values)) _hover = null;
  }

  void _select(double dx, ChartScale scale, int length) {
    final i = scale.nearest(dx, length);
    if (i != _hover) setState(() => _hover = i);
  }

  void _unselect() {
    if (_hover != null) setState(() => _hover = null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: context.type.caption),
        const SizedBox(height: Gap.xs),
        SizedBox(
          height: Metrics.chartHeight,
          child: LayoutBuilder(
            builder: (context, box) =>
                _plot(context, Size(box.maxWidth, Metrics.chartHeight)),
          ),
        ),
      ],
    );
  }

  Widget _plot(BuildContext context, Size size) {
    final c = context.colors;
    final type = context.type;
    final data = widget.data;
    final series = data != null && data.values.length >= 2 ? data : null;
    final scaler = MediaQuery.textScalerOf(context);
    final tickStyle = numberStyle.copyWith(
      fontSize: Metrics.chartTickSize,
      color: c.textDim,
    );

    var low = 0.0;
    var high = 1.0;
    var count = 2;
    if (series != null) {
      low = series.values.reduce(math.min);
      high = series.values.reduce(math.max);
      count = series.values.length;
    }
    ChartScale scaleWith(double left) => ChartScale(
          size: size,
          min: low,
          max: high,
          count: count,
          left: left,
        );

    var scale = scaleWith(ChartScale.marginLeft);
    final ticks = series == null ? const <String>[] : scale.tickLabels();
    // A number is never cut off: widen the left margin for a long label.
    var left = ChartScale.marginLeft;
    for (final tick in ticks) {
      final painter = _textPainter(tick, tickStyle, TextDirection.ltr, scaler);
      left = math.max(left, painter.width + Gap.sm);
      painter.dispose();
    }
    if (left != scale.left) scale = scaleWith(left);

    final hover = series == null || !scale.fits ? null : _hover;

    final chart = Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            key: ChartFrame.plotKey,
            painter: _FramePainter(
              scale: scale,
              colors: c,
              ticks: ticks,
              series: series,
              hover: hover,
              tickStyle: tickStyle,
              labelStyle: type.caption,
              textDirection: Directionality.of(context),
              textScaler: scaler,
            ),
          ),
        ),
        if (series == null)
          Positioned.fill(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                child: Text(
                  widget.emptyText,
                  style: type.caption,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        if (series != null && hover != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomSingleChildLayout(
                delegate: _ReadoutLayout(
                  Offset(scale.x(hover), scale.y(series.values[hover])),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.surfaceHigh,
                    border: Border.all(
                      color: c.outline,
                      width: Metrics.hairline,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Gap.sm,
                      vertical: Gap.xxs,
                    ),
                    child: Text(
                      series.readout(hover),
                      key: ChartFrame.readoutKey,
                      style: tickStyle.copyWith(color: c.text),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    if (series == null || !scale.fits) return chart;
    final length = series.values.length;
    return TapRegion(
      onTapOutside: (_) => _unselect(),
      child: MouseRegion(
        onHover: (e) => _select(e.localPosition.dx, scale, length),
        onExit: (_) => _unselect(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _select(d.localPosition.dx, scale, length),
          onHorizontalDragUpdate: (d) =>
              _select(d.localPosition.dx, scale, length),
          child: chart,
        ),
      ),
    );
  }
}

TextPainter _textPainter(
  String text,
  TextStyle style,
  TextDirection direction,
  TextScaler scaler,
) =>
    TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();

class _ReadoutLayout extends SingleChildLayoutDelegate {
  const _ReadoutLayout(this.point);

  final Offset point;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      ChartScale.readoutOffset(point, size, childSize);

  @override
  bool shouldRelayout(_ReadoutLayout oldDelegate) => oldDelegate.point != point;
}

class _FramePainter extends CustomPainter {
  const _FramePainter({
    required this.scale,
    required this.colors,
    required this.ticks,
    required this.series,
    required this.hover,
    required this.tickStyle,
    required this.labelStyle,
    required this.textDirection,
    required this.textScaler,
  });

  final ChartScale scale;
  final TraderColors colors;
  final List<String> ticks;
  final ChartData? series;
  final int? hover;
  final TextStyle tickStyle;
  final TextStyle labelStyle;

  /// Direction of the words under the plot; the plot itself ignores it.
  final TextDirection textDirection;
  final TextScaler textScaler;

  Paint _line(Color color, [double width = Metrics.hairline]) => Paint()
    ..color = color
    ..strokeWidth = width
    ..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    if (!scale.fits) return;
    final plot = scale.plot;

    final grid = _line(colors.gridLine);
    for (var k = 0; k < ChartScale.rows; k++) {
      final y = scale.gridY(k);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      if (k < ticks.length) {
        final label =
            _textPainter(ticks[k], tickStyle, TextDirection.ltr, textScaler);
        label.paint(
          canvas,
          Offset(plot.left - Gap.sm - label.width, y - label.height / 2),
        );
        label.dispose();
      }
    }
    final axis = _line(colors.outline);
    canvas.drawLine(plot.topLeft, plot.bottomLeft, axis);
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, axis);

    final data = series;
    if (data == null) return;
    final values = data.values;
    Offset at(int i) => Offset(scale.x(i), scale.y(values[i]));

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      path,
      _line(colors.accent, Metrics.chartLine)..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      at(values.length - 1),
      Metrics.chartDot,
      Paint()..color = colors.accent,
    );

    final start =
        _textPainter(data.startLabel, labelStyle, textDirection, textScaler);
    start.paint(canvas, Offset(plot.left, size.height - start.height));
    start.dispose();
    final end =
        _textPainter(data.endLabel, labelStyle, textDirection, textScaler);
    end.paint(
      canvas,
      Offset(plot.right - end.width, size.height - end.height),
    );
    end.dispose();

    final i = hover;
    if (i == null || i >= values.length) return;
    final point = at(i);
    canvas.drawLine(
      Offset(point.dx, plot.top),
      Offset(point.dx, plot.bottom),
      _line(colors.textDim),
    );
    canvas.drawCircle(point, Metrics.chartDot, Paint()..color = colors.bg);
    canvas.drawCircle(
      point,
      Metrics.chartDot,
      _line(colors.accent, Metrics.rule),
    );
  }

  // The scale and the texts are rebuilt with the widget: always repaint.
  @override
  bool shouldRepaint(_FramePainter oldDelegate) => true;
}
