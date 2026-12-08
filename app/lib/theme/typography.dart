import 'package:flutter/material.dart';

import 'tokens.dart';

/// Bundled font families (see assets/fonts/README.md and pubspec.yaml).
abstract final class Fonts {
  static const String inter = 'Inter';
  static const String vazirmatn = 'Vazirmatn';

  /// Fallback chain: Inter first, then Vazirmatn for Persian glyphs.
  static const List<String> fallback = [vazirmatn];
}

/// Style for every figure on screen: always Inter (also inside the Persian
/// UI) with tabular figures and slashed zero, so columns line up.
const TextStyle numberStyle = TextStyle(
  fontFamily: Fonts.inter,
  fontFamilyFallback: Fonts.fallback,
  fontFeatures: [FontFeature.tabularFigures(), FontFeature.slashedZero()],
);

/// The four text styles of docs/DESIGN.md section 3.2 plus the wordmark.
///
/// Only weights 400 and 500 are used (the wordmark is 600). Persian runs 1 px
/// larger for body and caption, and wrapping Persian text gets line height 1.7
/// (Latin 1.4), so the set depends on the locale.
class TraderType extends ThemeExtension<TraderType> {
  const TraderType({
    required this.display,
    required this.displayCompact,
    required this.title,
    required this.body,
    required this.caption,
    required this.wordmark,
  });

  /// Hero figure: 28 / 500 (figures: Inter, tabular, slashed zero).
  final TextStyle display;

  /// Hero figure on touch devices or a workspace under 640 px: 24 / 500.
  final TextStyle displayCompact;

  /// Screen title: 18 / 500.
  final TextStyle title;

  /// Labels, values, navigation: 13 / 400 (Persian 14).
  final TextStyle body;

  /// Sub-titles, units, notices, group labels: 12 / 400, textDim (Persian 13).
  final TextStyle caption;

  /// LOGIVEX only: Inter 13 / 600, +2.6 letter-spacing.
  final TextStyle wordmark;

  static const double _latinHeight = 1.4;
  static const double _persianHeight = 1.7;

  factory TraderType.forLocale(Locale locale, TraderColors c) {
    final fa = locale.languageCode == 'fa';
    final wrapHeight = fa ? _persianHeight : _latinHeight;

    TextStyle text({
      required double size,
      required FontWeight weight,
      required Color color,
      double height = _latinHeight,
    }) =>
        TextStyle(
          fontFamily: Fonts.inter,
          fontFamilyFallback: Fonts.fallback,
          fontSize: size,
          fontWeight: weight,
          height: height,
          letterSpacing: 0,
          color: color,
        );

    final figure = numberStyle.copyWith(
      fontWeight: FontWeight.w500,
      height: _latinHeight,
      letterSpacing: 0,
      color: c.text,
    );

    return TraderType(
      display: figure.copyWith(fontSize: 28),
      displayCompact: figure.copyWith(fontSize: 24),
      title: text(size: 18, weight: FontWeight.w500, color: c.text),
      body: text(
        size: fa ? 14 : 13,
        weight: FontWeight.w400,
        color: c.text,
        height: wrapHeight,
      ),
      caption: text(
        size: fa ? 13 : 12,
        weight: FontWeight.w400,
        color: c.textDim,
        height: wrapHeight,
      ),
      wordmark: TextStyle(
        fontFamily: Fonts.inter,
        fontFamilyFallback: Fonts.fallback,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 2.6,
        color: c.text,
      ),
    );
  }

  @override
  TraderType copyWith({
    TextStyle? display,
    TextStyle? displayCompact,
    TextStyle? title,
    TextStyle? body,
    TextStyle? caption,
    TextStyle? wordmark,
  }) =>
      TraderType(
        display: display ?? this.display,
        displayCompact: displayCompact ?? this.displayCompact,
        title: title ?? this.title,
        body: body ?? this.body,
        caption: caption ?? this.caption,
        wordmark: wordmark ?? this.wordmark,
      );

  @override
  TraderType lerp(ThemeExtension<TraderType>? other, double t) {
    if (other is! TraderType) return this;
    return TraderType(
      display: TextStyle.lerp(display, other.display, t)!,
      displayCompact: TextStyle.lerp(displayCompact, other.displayCompact, t)!,
      title: TextStyle.lerp(title, other.title, t)!,
      body: TextStyle.lerp(body, other.body, t)!,
      caption: TextStyle.lerp(caption, other.caption, t)!,
      wordmark: TextStyle.lerp(wordmark, other.wordmark, t)!,
    );
  }
}

extension TraderTypeTheme on BuildContext {
  TraderType get type => Theme.of(this).extension<TraderType>()!;
}
