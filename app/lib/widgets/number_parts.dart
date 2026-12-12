/// Layout-only split of a core cell text (docs/DESIGN.md section 4). The core
/// text itself is never altered; copying always uses it.
library;

import '../l10n/persian_digits.dart';

const String minusSign = '\u2212';
const String notApplicableDash = '\u2013';
const String emptyDash = '\u2014';

final RegExp _numeric = RegExp(r'^([+-]?)(\d[\d,]*)(\.\d+)?([%xR]?)$');
final RegExp _leadingMinus = RegExp(r'^-(?=\d)');
final RegExp _nonZero = RegExp('[1-9]');

class NumberParts {
  const NumberParts(this.sign, this.integer, this.fraction, this.suffix);

  final String sign;
  final String integer;

  /// Includes the decimal point; empty when there is none.
  final String fraction;
  final String suffix;

  String get head => '$sign$integer';
  String get display => '$head$fraction$suffix';

  /// The same parts with Persian digits, thousands comma, decimal point and
  /// percent sign (Settings > Persian digits). Sign and the suffix letters x
  /// and R stay as they are; the split is made first, so the layout is the
  /// same.
  NumberParts persian() => NumberParts(
        sign,
        persianNumber(integer),
        persianNumber(fraction),
        persianNumber(suffix),
      );

  /// Null for words, `-`, nan, inf and exponent forms.
  static NumberParts? tryParse(String text) {
    final m = _numeric.firstMatch(text);
    if (m == null) return null;
    final integer = m[2]!;
    final fraction = m[3] ?? '';
    // Zero has no sign; a minus is shown as the true minus.
    final zero = !_nonZero.hasMatch('$integer$fraction');
    final sign = zero ? '' : (m[1] == '-' ? minusSign : m[1]!);
    return NumberParts(sign, integer, fraction, m[4]!);
  }
}

/// Display form of a core text that is not split into parts.
String plainDisplay(String text) => text == '-'
    ? notApplicableDash
    : text.replaceFirst(_leadingMinus, minusSign);
