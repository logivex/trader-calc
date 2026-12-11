import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/tokens.dart';
import '../../theme/typography.dart';

/// Frame of a calculator screen (docs/DESIGN.md sections 6 and 7): the header
/// (title, one-sentence sub-title, actions at inline-end) and below it the
/// inputs pane, the results pane and, for some calculators, the chart.
///
/// From a workspace width of 640 the panes sit side by side (inputs 320,
/// results 380, gutter 32; they shrink in proportion when the room is short);
/// below that they stack in the order inputs, results, chart. A chart sits
/// under the results, and from a workspace width of 1000 in a third column
/// (300 and up). The row order mirrors in RTL.
class CalcLayout extends StatelessWidget {
  const CalcLayout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.inputs,
    required this.results,
    this.chart,
  });

  static const double inputsWidth = 320;
  static const double resultsWidth = 380;
  static const double chartWidth = 300;
  static const double gutter = 32;

  /// Workspace width (padding included) from which the panes sit side by side.
  static const double twoColumnFrom = 640;

  /// Workspace width from which a chart gets its own column.
  static const double threeColumnFrom = 1000;

  final String title;
  final String subtitle;

  /// The text buttons at inline-end of the header.
  final Widget actions;
  final Widget inputs;

  /// Builds the results pane; `compact` is true when the panes are stacked.
  final Widget Function(BuildContext context, bool compact) results;

  /// The chart pane, or null.
  final Widget? chart;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    return LayoutBuilder(
      builder: (context, box) {
        // The workspace adds an outer padding of Gap.lg on both sides.
        final wide = box.maxWidth + 2 * Gap.lg >= twoColumnFrom;
        final titleBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: type.title),
            const SizedBox(height: Gap.xs),
            Text(subtitle, style: type.caption),
          ],
        );
        final header = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: Gap.md),
                  actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titleBlock,
                  const SizedBox(height: Gap.sm),
                  actions,
                ],
              );

        final side = chart;

        final Widget panes;
        if (side != null && box.maxWidth + 2 * Gap.lg >= threeColumnFrom) {
          final room = box.maxWidth - 2 * gutter;
          // Short of room, all three shrink in proportion.
          final share = math.min(
            1.0,
            room / (inputsWidth + resultsWidth + chartWidth),
          );
          panes = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: inputsWidth * share, child: inputs),
              const SizedBox(width: gutter),
              SizedBox(
                width: resultsWidth * share,
                child: results(context, false),
              ),
              const SizedBox(width: gutter),
              Expanded(child: side),
            ],
          );
        } else if (wide) {
          final room = box.maxWidth - gutter;
          final share = room / (inputsWidth + resultsWidth);
          panes = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: math.min(inputsWidth, inputsWidth * share),
                child: inputs,
              ),
              const SizedBox(width: gutter),
              SizedBox(
                width: math.min(resultsWidth, resultsWidth * share),
                child: side == null
                    ? results(context, false)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          results(context, false),
                          const SizedBox(height: Gap.lg),
                          side,
                        ],
                      ),
              ),
            ],
          );
        } else {
          panes = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              inputs,
              const SizedBox(height: Gap.lg),
              results(context, true),
              if (side != null) ...[const SizedBox(height: Gap.lg), side],
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [header, const SizedBox(height: Gap.lg), panes],
        );
      },
    );
  }
}
