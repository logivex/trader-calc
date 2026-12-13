import 'package:flutter/material.dart';

import 'tokens.dart';

/// Sizes and motion shared by the base input components (docs/DESIGN.md
/// section 3.3 and 6). Widgets read them from here instead of typing numbers.
abstract final class Metrics {
  /// Row height on pointer devices.
  static const double rowPointer = 28;

  /// Row height on touch devices (Android).
  static const double rowTouch = 40;

  /// Every line in the UI is a 1 px hairline.
  static const double hairline = 1;

  /// Gap between a control and its 1 px focus outline.
  static const double focusGap = 2;

  /// Width of the value area of a number field.
  static const double valueWidth = 96;

  /// Minimum width of the 2-character unit slot of a number field.
  static const double unitWidth = 20;

  /// Selection rule of nav items and index rows (2 px accent).
  static const double rule = 2;

  /// Width a result row keeps for its label before the value wraps.
  static const double labelMinWidth = 96;

  /// Smallest size the hero figure scales down to.
  static const double heroMinSize = 20;

  /// Height of a chart plot (Python comp canvas).
  static const double chartHeight = 200;

  /// Height of one bar row of the drawdown and liquidation charts (Python
  /// `rh`, about 24 px).
  static const double chartBarRow = 24;

  /// Height of the risk / reward bar (Python `bh`, 36 px).
  static const double chartRrBar = 32;

  /// Height of the empty risk / reward frame.
  static const double chartRrHeight = 112;

  /// Height of the Fibonacci bar (Python `bh`, 24 px).
  static const double chartLevelBar = 24;

  /// How far a Fibonacci tick reaches beyond the bar (Python 4 px).
  static const double chartTickExt = 4;

  /// Height of the empty Fibonacci frame.
  static const double chartFibHeight = 112;

  /// Shortest bar that is still drawn (Python `max(bw, 2)`).
  static const double chartBarMin = 2;

  /// Line height of the figures inside the bar charts.
  static const double chartLineHeight = 1.4;

  /// Size of the chart tick labels and readout.
  static const double chartTickSize = 12;

  /// Width of the primary chart series.
  static const double chartLine = 1.5;

  /// Radius of the end and hover marks of a chart.
  static const double chartDot = 4;

  /// Height of one key of the scientific keypad on pointer devices; a bit
  /// taller than a row because a key is a target to hit, not a line of text.
  static const double sciKeyPointer = 36;

  /// The same on touch devices.
  static const double sciKeyTouch = 48;

  /// The scientific keypad and its history keep these widths on wide
  /// windows (Python: 3 parts to 2); spare width stays empty.
  static const double sciCalcMaxWidth = 400;
  static const double sciHistoryMaxWidth = 320;

  /// The history list scrolls inside this height.
  static const double sciHistoryMaxHeight = 400;

  /// Command palette (docs/DESIGN.md section 6; height and top as Python).
  static const double paletteWidth = 480;
  static const double paletteMaxHeight = 380;
  static const double paletteTop = 80;

  /// Hover time before a shortcut tooltip shows.
  static const Duration tooltipDelay = Duration(milliseconds: 500);

  /// How long the "copied" underline stays.
  static const Duration copiedMark = Duration(milliseconds: 600);

  /// One sweep of the indeterminate loading line (docs/DESIGN.md section 8).
  static const Duration loadingSweep = Duration(milliseconds: 1200);

  /// Share of the loading line the moving accent mark covers.
  static const double loadingMark = 0.3;

  /// Screen change: fade only (docs/DESIGN.md section 3.3: 150 to 250 ms).
  static const Duration screenFade = Duration(milliseconds: 200);

  /// Hover and focus colour change.
  static const Duration stateMotion = Duration(milliseconds: 120);

  static bool isTouch(BuildContext context) =>
      switch (Theme.of(context).platform) {
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.fuchsia =>
          true,
        _ => false,
      };

  static double rowHeight(BuildContext context) =>
      isTouch(context) ? rowTouch : rowPointer;

  static double sciKeyHeight(BuildContext context) =>
      isTouch(context) ? sciKeyTouch : sciKeyPointer;

  /// [stateMotion], or zero when the platform asks for reduced motion.
  static Duration motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : stateMotion;

  /// [screenFade], or zero when the platform asks for reduced motion.
  static Duration screenMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : screenFade;
}

/// Colours derived from the tokens for interaction states.
extension TraderStateColors on TraderColors {
  /// Hover on any row: text colour at 4% alpha.
  Color get hoverTint => text.withValues(alpha: 0.04);

  /// Fully transparent, the resting fill of a hoverable row.
  Color get clear => text.withValues(alpha: 0);

  /// Chart gridlines: outline at 50% alpha.
  Color get gridLine => outline.withValues(alpha: 0.5);

  /// Outer band of a fan chart (5th to 95th percentile).
  Color get bandOuter => accent.withValues(alpha: 0.12);

  /// Inner band (25th to 75th), painted over the outer one.
  Color get bandInner => accent.withValues(alpha: 0.16);

  /// Text selection fill.
  Color get selectionTint => accent.withValues(alpha: 0.3);
}
