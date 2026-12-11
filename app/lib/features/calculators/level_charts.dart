import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:trader_core/trader_core.dart';

import '../../l10n/calc_texts.dart';
import '../../l10n/strings.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import 'level_chart_data.dart';

/// Keys the tests use to find the parts of the level charts.
abstract final class LevelChartKeys {
  static const fibPlot = ValueKey<String>('fib-plot');
  static const fibBar = ValueKey<String>('fib-bar');
  static const fibOte = ValueKey<String>('fib-ote');
  static const fibNow = ValueKey<String>('fib-now');
  static const pivotPlot = ValueKey<String>('pivot-plot');

  static ValueKey<String> fibTick(double ratio) =>
      ValueKey<String>('fib-tick-${fmtG(ratio)}');

  static ValueKey<String> fibRatio(double ratio) =>
      ValueKey<String>('fib-ratio-${fmtG(ratio)}');

  static ValueKey<String> fibPrice(double ratio) =>
      ValueKey<String>('fib-price-${fmtG(ratio)}');

  static ValueKey<String> pivotLine(String name) =>
      ValueKey<String>('pivot-line-$name');

  static ValueKey<String> pivotName(String name) =>
      ValueKey<String>('pivot-name-$name');

  static ValueKey<String> pivotPrice(String name) =>
      ValueKey<String>('pivot-price-$name');
}

/// Fibonacci (Python `draw_fib`): one bar from ratio 0 to 1 with the OTE zone
/// marked, a tick and a ratio under each level, the price over the key ones
/// and a rule where the current price sits. Without a result the frame stays
/// and says so.
class FibonacciChart extends StatelessWidget {
  const FibonacciChart({super.key, required this.s, required this.result});

  final S s;
  final CalcCells? result;

  @override
  Widget build(BuildContext context) {
    final data = result == null ? null : FibChartData.fromCtx(result!.ctx);
    return _Frame(
      title: s.chartFibTitle,
      child: data == null
          ? _Empty(text: s.chartEmpty, height: Metrics.chartFibHeight)
          : _FibBar(s: s, data: data),
    );
  }
}

/// Pivot points (Python `draw_pivot`): one line per level at its price, the
/// name before the line and the price after it. Without a result the frame
/// stays and says so.
class PivotChart extends StatelessWidget {
  const PivotChart({super.key, required this.s, required this.result});

  final S s;
  final CalcCells? result;

  @override
  Widget build(BuildContext context) {
    final data = result == null ? null : PivotChartData.fromCtx(result!.ctx);
    return _Frame(
      title: s.chartPivotTitle,
      child: data == null
          ? _Empty(text: s.chartEmpty, height: Metrics.chartHeight)
          : _PivotLadder(data: data),
    );
  }
}

/// Caption title over the chart body; no box (docs/DESIGN.md section 6).
class _Frame extends StatelessWidget {
  const _Frame({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: context.type.caption),
        const SizedBox(height: Gap.xs),
        child,
      ],
    );
  }
}

/// The frame without a result: a caption where the chart will be.
class _Empty extends StatelessWidget {
  const _Empty({required this.text, required this.height});

  final String text;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.md),
          child: Text(
            text,
            style: context.type.caption,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

double _textWidth(InlineSpan text, TextScaler scaler) {
  final painter = TextPainter(
    text: text,
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// Height of one line in the tallest of [styles], measured: the renderer
/// rounds line heights (12 px at 1.4 is 17 px, not 16.8), so rows computed
/// from the font size would be a little short and their texts would touch.
double _lineHeight(Iterable<TextStyle> styles, TextScaler scaler) {
  var height = 0.0;
  for (final style in styles) {
    final painter = TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    height = math.max(height, painter.height);
    painter.dispose();
  }
  return height;
}

/// A line of text that never wraps, placed at [left] and [top].
Widget _label(
  Key? key,
  InlineSpan text,
  double left,
  double top,
) =>
    Positioned(
      left: left,
      top: top,
      child: Text.rich(
        text,
        key: key,
        maxLines: 1,
        softWrap: false,
      ),
    );

/// The Fibonacci bar. The plot never mirrors (docs/DESIGN.md section 10), so
/// the whole bar is left to right in Persian too.
class _FibBar extends StatelessWidget {
  const _FibBar({required this.s, required this.data});

  final S s;
  final FibChartData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final scaler = MediaQuery.textScalerOf(context);
    final figure = numberStyle.copyWith(
      fontSize: Metrics.chartTickSize,
      height: Metrics.chartLineHeight,
    );
    // Persian captions are a pixel larger than the figures, and their
    // wrapping line height (1.7) is not wanted here: the rows have a fixed
    // height, the one of the tallest text in them.
    final wordStyle = type.caption.copyWith(height: Metrics.chartLineHeight);
    final lineH = _lineHeight([figure, wordStyle], scaler);

    TextSpan figureSpan(String text, Color color) =>
        TextSpan(text: text, style: figure.copyWith(color: color));

    TextSpan wordSpan(String text, Color color) =>
        TextSpan(text: text, style: wordStyle.copyWith(color: color));

    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          const barLeft = Gap.lg;
          final barWidth = math.max(width - 2 * Gap.lg, 1.0);
          double x(double ratio) => barLeft + barWidth * ratio;

          // Labels: the price over each key tick, the ratio under each tick.
          final priceSpans = [
            for (final r in fibKeyTicks)
              figureSpan(chartNumber(fmtNum(data.price(r))), c.text),
          ];
          final ratioSpans = [
            for (final r in fibTicks) figureSpan(fmtG(r), c.textDim),
          ];
          final prices = stackLabels(
            centers: [for (final r in fibKeyTicks) x(r)],
            widths: [for (final t in priceSpans) _textWidth(t, scaler)],
            room: width,
            gap: Gap.xs,
          );
          final ratios = stackLabels(
            centers: [for (final r in fibTicks) x(r)],
            widths: [for (final t in ratioSpans) _textWidth(t, scaler)],
            room: width,
            gap: Gap.xs,
          );
          final priceRows =
              prices.fold<int>(0, (a, p) => math.max(a, p.row + 1));
          final ratioRows =
              ratios.fold<int>(0, (a, p) => math.max(a, p.row + 1));

          // Vertical layout, top down.
          const oteTop = 0.0;
          final priceTop = oteTop + lineH + Gap.xs;
          final barTop = priceTop + priceRows * lineH + Metrics.chartTickExt;
          final barBottom = barTop + Metrics.chartLevelBar;
          final ratioTop = barBottom + Metrics.chartTickExt + Gap.xxs;
          var y = ratioTop + ratioRows * lineH;
          final now = data.nowRatio;
          final nowTop = y + Gap.xs;
          if (now != null) y = nowTop + lineH;
          final endsTop = y + Gap.xs;
          final height = endsTop + lineH;

          final ote = wordSpan(s.chartOteZone, c.warn);
          final oteWidth = _textWidth(ote, scaler);
          final oteLeft = (x(fibOteCaptionAt) - oteWidth / 2)
              .clamp(0.0, math.max(0.0, width - oteWidth))
              .toDouble();

          final high = wordSpan(s.calcText('fib.in.high'), c.textDim);
          final low = wordSpan(s.calcText('fib.in.low'), c.textDim);
          final leftEnd = data.up ? high : low;
          final rightEnd = data.up ? low : high;
          final rightWidth = _textWidth(rightEnd, scaler);

          final label = now == null
              ? null
              : TextSpan(
                  children: [
                    wordSpan(s.chartNow, c.accent),
                    figureSpan(
                      '  ${chartNumber(fmtNum(data.current!))}',
                      c.accent,
                    ),
                  ],
                );
          final labelWidth = label == null ? 0.0 : _textWidth(label, scaler);

          return SizedBox(
            key: LevelChartKeys.fibPlot,
            height: height,
            child: Stack(
              children: [
                _label(null, ote, oteLeft, oteTop),
                for (var i = 0; i < fibKeyTicks.length; i++)
                  _label(
                    LevelChartKeys.fibPrice(fibKeyTicks[i]),
                    priceSpans[i],
                    prices[i].left,
                    priceTop + (priceRows - 1 - prices[i].row) * lineH,
                  ),
                // Track, OTE zone, then the ticks over both.
                Positioned(
                  key: LevelChartKeys.fibBar,
                  left: barLeft,
                  top: barTop,
                  width: barWidth,
                  height: Metrics.chartLevelBar,
                  child: ColoredBox(color: c.outline),
                ),
                Positioned(
                  key: LevelChartKeys.fibOte,
                  left: x(fibOteFrom),
                  top: barTop,
                  width: x(fibOteTo) - x(fibOteFrom),
                  height: Metrics.chartLevelBar,
                  child: ColoredBox(color: c.warn),
                ),
                for (final r in fibTicks)
                  Positioned(
                    key: LevelChartKeys.fibTick(r),
                    left: x(r) - Metrics.hairline / 2,
                    top: barTop - Metrics.chartTickExt,
                    width: Metrics.hairline,
                    height: Metrics.chartLevelBar + 2 * Metrics.chartTickExt,
                    child: ColoredBox(
                      color: fibKeyTicks.contains(r) ? c.text : c.textDim,
                    ),
                  ),
                if (now != null)
                  Positioned(
                    left: x(now) - Metrics.rule / 2,
                    top: barTop - Metrics.chartTickExt,
                    width: Metrics.rule,
                    height: Metrics.chartLevelBar + 2 * Metrics.chartTickExt,
                    child: ColoredBox(color: c.accent),
                  ),
                for (var i = 0; i < fibTicks.length; i++)
                  _label(
                    LevelChartKeys.fibRatio(fibTicks[i]),
                    ratioSpans[i],
                    ratios[i].left,
                    ratioTop + ratios[i].row * lineH,
                  ),
                if (now != null && label != null)
                  _label(
                    LevelChartKeys.fibNow,
                    label,
                    (x(now) - labelWidth / 2)
                        .clamp(0.0, math.max(0.0, width - labelWidth))
                        .toDouble(),
                    nowTop,
                  ),
                _label(null, leftEnd, 0, endsTop),
                _label(
                  null,
                  rightEnd,
                  math.max(0.0, width - rightWidth),
                  endsTop,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The pivot ladder: levels at their price from top (highest) to bottom,
/// left to right in both languages.
class _PivotLadder extends StatelessWidget {
  const _PivotLadder({required this.data});

  final PivotChartData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final scaler = MediaQuery.textScalerOf(context);
    final figure = numberStyle.copyWith(
      fontSize: Metrics.chartTickSize,
      height: Metrics.chartLineHeight,
    );
    final lineH = _lineHeight([figure], scaler);

    final nameSpans = [
      for (final l in data.levels)
        TextSpan(
          text: l.name,
          style: figure.copyWith(color: l.isPivot ? c.accent : c.textDim),
        ),
    ];
    final priceSpans = [
      for (final l in data.levels)
        TextSpan(
          text: chartNumber(fmtNum(l.price)),
          style: figure.copyWith(color: c.text),
        ),
    ];
    var nameWidth = 0.0;
    var priceWidth = 0.0;
    for (var i = 0; i < data.levels.length; i++) {
      nameWidth = math.max(nameWidth, _textWidth(nameSpans[i], scaler));
      priceWidth = math.max(priceWidth, _textWidth(priceSpans[i], scaler));
    }

    // Python: y0 = 16, y1 = h - 16.
    const top = Gap.md;
    const bottom = Metrics.chartHeight - Gap.md;
    final ys = [
      for (final l in data.levels) top + (bottom - top) * (1 - l.share),
    ];
    // The lines stay at their price; only the texts move apart.
    final labelYs = spreadLabels(
      ys,
      height: lineH,
      min: lineH / 2,
      max: Metrics.chartHeight - lineH / 2,
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          final lineLeft = nameWidth + Gap.sm;
          final lineRight = math.max(lineLeft, width - priceWidth - Gap.sm);
          return SizedBox(
            key: LevelChartKeys.pivotPlot,
            height: Metrics.chartHeight,
            child: Stack(
              children: [
                for (var i = 0; i < data.levels.length; i++) ...[
                  Positioned(
                    key: LevelChartKeys.pivotLine(data.levels[i].name),
                    left: lineLeft,
                    top: ys[i] -
                        (data.levels[i].isPivot
                                ? Metrics.rule
                                : Metrics.hairline) /
                            2,
                    width: lineRight - lineLeft,
                    height: data.levels[i].isPivot
                        ? Metrics.rule
                        : Metrics.hairline,
                    child: ColoredBox(
                      color: data.levels[i].isPivot ? c.accent : c.textDim,
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: labelYs[i] - lineH / 2,
                    width: nameWidth,
                    child: Text.rich(
                      nameSpans[i],
                      key: LevelChartKeys.pivotName(data.levels[i].name),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                  _label(
                    LevelChartKeys.pivotPrice(data.levels[i].name),
                    priceSpans[i],
                    lineRight + Gap.sm,
                    labelYs[i] - lineH / 2,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
