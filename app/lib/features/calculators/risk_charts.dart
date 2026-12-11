import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:trader_core/trader_core.dart';

import '../../l10n/strings.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import 'risk_chart_data.dart';

/// Keys the tests use to find the parts of the risk charts.
abstract final class RiskChartKeys {
  static const rrBar = ValueKey<String>('rr-bar');
  static const rrRisk = ValueKey<String>('rr-risk');
  static const rrReward = ValueKey<String>('rr-reward');
  static const rrEntry = ValueKey<String>('rr-entry');
  static const bars = ValueKey<String>('risk-bars');

  static ValueKey<String> row(int index) =>
      ValueKey<String>('risk-bar-row-$index');
}

/// Risk / reward (Python `draw_rr`): one bar split at the entry, the risk
/// side in neg and the reward side in pos, with stop, entry and target named
/// under and over it. Without a result the frame stays and says so.
class RiskRewardChart extends StatelessWidget {
  const RiskRewardChart({super.key, required this.s, required this.result});

  final S s;
  final CalcCells? result;

  @override
  Widget build(BuildContext context) {
    final data = result == null ? null : RrBarData.fromCtx(result!.ctx);
    return _Frame(
      title: s.chartRrTitle,
      child: data == null
          ? _Empty(text: s.chartEmpty, height: Metrics.chartRrHeight)
          : _RrBar(s: s, data: data),
    );
  }
}

/// Drawdown (Python `draw_dd`): the gain that recovers each drawdown. The
/// reference rows (10% to 90%) are always there, like in Python; the user's
/// own drawdown is the first row once there is a result.
class DrawdownChart extends StatelessWidget {
  const DrawdownChart({super.key, required this.s, required this.result});

  final S s;
  final CalcCells? result;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rows = ddRows(result?.ctx ?? const {});
    return _Frame(
      title: s.chartDdTitle,
      child: _BarRows(
        rows: [
          for (final r in rows)
            _BarSpec(
              tag: r.you ? s.chartYou : null,
              label: chartNumber('-${_fixed(r.drawdown, 0)}%'),
              value: chartNumber('+${_fixed(r.gain, 0)}%'),
              share: r.share,
              barColor: r.you ? c.accent : c.textDim,
              labelColor: r.you ? c.text : c.textDim,
              valueColor: r.you ? c.pos : c.textDim,
            ),
        ],
      ),
    );
  }
}

/// Liquidation (Python `draw_liq`): the distance to the liquidation price at
/// a few leverages and at the user's own. Without a result the frame stays
/// and says so.
class LiquidationChart extends StatelessWidget {
  const LiquidationChart({super.key, required this.s, required this.result});

  final S s;
  final CalcCells? result;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rows = result == null ? const <LiqRow>[] : liqRows(result!.ctx);
    return _Frame(
      title: s.chartLiqTitle,
      child: rows.isEmpty
          ? _Empty(
              text: s.chartEmpty,
              height: (liqReferences.length + 1) * Metrics.chartBarRow,
            )
          : _BarRows(
              rows: [
                for (final r in rows)
                  _BarSpec(
                    label: chartNumber('${fmtG(r.leverage)}x'),
                    value: '${chartNumber('-${_fixed(r.distance, 2)}%')}'
                        '  @ ${chartNumber(fmtNum(r.price))}',
                    share: r.share,
                    barColor: r.you ? c.accent : c.textDim,
                    labelColor: r.you ? c.text : c.textDim,
                    valueColor: r.you ? c.neg : c.textDim,
                  ),
              ],
            ),
    );
  }
}

/// Python `f"{x:.{decimals}f}"` without a thousands separator.
String _fixed(double x, int decimals) => fmtFixed(x, decimals, grouping: false);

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

double _width(String text, TextStyle style, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// The risk / reward bar. The plot never mirrors (docs/DESIGN.md section
/// 10), so the whole bar is left to right in Persian too.
class _RrBar extends StatelessWidget {
  const _RrBar({required this.s, required this.data});

  final S s;
  final RrBarData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final scaler = MediaQuery.textScalerOf(context);
    final figure = numberStyle.copyWith(
      fontSize: Metrics.chartTickSize,
      height: Metrics.chartLineHeight,
      color: c.textDim,
    );
    final inside = numberStyle.copyWith(
      fontSize: Metrics.chartTickSize,
      height: Metrics.chartLineHeight,
      color: c.bg,
    );
    final rewardText = s.chartRewardR(_fixed(data.rr, 2));

    TextSpan tagged(String word, Color color, String number) => TextSpan(
          children: [
            TextSpan(text: word, style: type.caption.copyWith(color: color)),
            TextSpan(text: '  $number', style: figure),
          ],
        );

    Widget tag(String word, Color color, double price) => Text.rich(
          tagged(word, color, chartNumber(fmtNum(price))),
          maxLines: 1,
        );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          final risk = width * data.riskShare;
          final reward = width - risk;

          final entry = tagged(
            s.chartEntry,
            c.text,
            chartNumber(fmtNum(data.entry)),
          );
          final entryPainter = TextPainter(
            text: entry,
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final entrySize = entryPainter.size;
          entryPainter.dispose();
          // The label is centred on the entry, and kept inside the bar.
          final entryLeft = (risk - entrySize.width / 2)
              .clamp(0.0, math.max(0.0, width - entrySize.width))
              .toDouble();

          bool fits(String text, double room) =>
              _width(text, inside, scaler) + 2 * Gap.xs <= room;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: entrySize.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: entryLeft,
                      top: 0,
                      child: Text.rich(
                        entry,
                        key: RiskChartKeys.rrEntry,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.xs),
              SizedBox(
                key: RiskChartKeys.rrBar,
                height: Metrics.chartRrBar,
                child: Stack(
                  children: [
                    Row(
                      children: [
                        Container(
                          key: RiskChartKeys.rrRisk,
                          width: risk,
                          color: c.neg,
                          alignment: Alignment.center,
                          child: fits(s.chartOneR, risk)
                              ? Text(
                                  s.chartOneR,
                                  style: inside,
                                  maxLines: 1,
                                  softWrap: false,
                                )
                              : null,
                        ),
                        Container(
                          key: RiskChartKeys.rrReward,
                          width: reward,
                          color: c.pos,
                          alignment: Alignment.center,
                          child: fits(rewardText, reward)
                              ? Text(
                                  rewardText,
                                  style: inside,
                                  maxLines: 1,
                                  softWrap: false,
                                )
                              : null,
                        ),
                      ],
                    ),
                    // The entry: a rule across both sides.
                    Positioned(
                      left: (risk - Metrics.rule / 2)
                          .clamp(0.0, math.max(0.0, width - Metrics.rule))
                          .toDouble(),
                      top: 0,
                      bottom: 0,
                      width: Metrics.rule,
                      child: ColoredBox(color: c.text),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.xs),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: Gap.md,
                runSpacing: Gap.xs,
                children: [
                  tag(s.chartStop, c.neg, data.stop),
                  tag(s.chartTarget, c.pos, data.target),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One bar of a [_BarRows] list.
class _BarSpec {
  const _BarSpec({
    required this.label,
    required this.value,
    required this.share,
    required this.barColor,
    required this.labelColor,
    required this.valueColor,
    this.tag,
  });

  /// A word before the label (the user's own row), or null.
  final String? tag;
  final String label;

  /// Text after the bar.
  final String value;

  /// Bar length from 0 to 1 of the room the bar has.
  final double share;
  final Color barColor;
  final Color labelColor;
  final Color valueColor;
}

/// Horizontal bars, one per row: label, hairline axis, bar, value after the
/// bar (Python `draw_dd` and `draw_liq`). Left to right in both languages.
class _BarRows extends StatelessWidget {
  const _BarRows({required this.rows});

  final List<_BarSpec> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final scaler = MediaQuery.textScalerOf(context);
    final figure = numberStyle.copyWith(
      fontSize: Metrics.chartTickSize,
      height: Metrics.chartLineHeight,
    );
    final word = type.caption;

    var labelWidth = 0.0;
    var valueWidth = 0.0;
    for (final r in rows) {
      final tag = r.tag == null ? 0.0 : _width(r.tag!, word, scaler) + Gap.xs;
      labelWidth = math.max(labelWidth, tag + _width(r.label, figure, scaler));
      valueWidth = math.max(valueWidth, _width(r.value, figure, scaler));
    }
    const thickness = Metrics.chartBarRow - 2 * Gap.xxs;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        key: RiskChartKeys.bars,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++)
            SizedBox(
              key: RiskChartKeys.row(i),
              height: Metrics.chartBarRow,
              child: Row(
                children: [
                  SizedBox(
                    width: labelWidth,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (rows[i].tag != null) ...[
                          Text(
                            rows[i].tag!,
                            style: word.copyWith(color: c.accent),
                            maxLines: 1,
                            softWrap: false,
                          ),
                          const SizedBox(width: Gap.xs),
                        ],
                        Text(
                          rows[i].label,
                          style: figure.copyWith(color: rows[i].labelColor),
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Container(
                    width: Metrics.hairline,
                    height: Metrics.chartBarRow,
                    color: c.outline,
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final room = math.max(
                          0.0,
                          box.maxWidth - valueWidth - Gap.sm,
                        );
                        final length = math.max(
                          rows[i].share * room,
                          Metrics.chartBarMin,
                        );
                        return Row(
                          children: [
                            Container(
                              width: length,
                              height: thickness,
                              color: rows[i].barColor,
                            ),
                            const SizedBox(width: Gap.sm),
                            Flexible(
                              child: Text(
                                rows[i].value,
                                style: figure.copyWith(
                                  color: rows[i].valueColor,
                                ),
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
