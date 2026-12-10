import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/tokens.dart';
import '../../theme/typography.dart';

/// Frame of a calculator screen (docs/DESIGN.md sections 6 and 7): the header
/// (title, one-sentence sub-title, actions at inline-end) and below it the
/// inputs pane and the results pane.
///
/// From a workspace width of 640 the panes sit side by side (inputs 320,
/// results 380, gutter 32; they shrink in proportion when the room is short);
/// below that they stack in the order inputs, results. The row order mirrors
/// in RTL. The third column (chart or price ladder) comes with the calculators
/// that have one.
class CalcLayout extends StatelessWidget {
  const CalcLayout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.inputs,
    required this.results,
  });

  static const double inputsWidth = 320;
  static const double resultsWidth = 380;
  static const double gutter = 32;

  /// Workspace width (padding included) from which the panes sit side by side.
  static const double twoColumnFrom = 640;

  final String title;
  final String subtitle;

  /// The text buttons at inline-end of the header.
  final Widget actions;
  final Widget inputs;

  /// Builds the results pane; `compact` is true when the panes are stacked.
  final Widget Function(BuildContext context, bool compact) results;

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

        final Widget panes;
        if (wide) {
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
                child: results(context, false),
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
