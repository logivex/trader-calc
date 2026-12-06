/// Python-compatible number formatting.
///
/// This is the riskiest part of the port: do NOT use `intl` or
/// `toStringAsFixed` for it. Python formats the exact binary value and rounds
/// ties to even; JS/Dart-style `toStringAsFixed` can differ on ties such as
/// `0.125`. These functions must match the golden strings exactly.
///
/// TODO(port): implement and unit-test (see `test/format_test.dart`).
library;

import 'dart:typed_data' show ByteData, Endian;

/// `f"{x:,.{decimals}f}"`, optionally with sign (`:+,.2f`) and no grouping.
///
/// Exact: the double is decomposed into `m * 2^e` and rounded half-to-even
/// with `BigInt` arithmetic only. The sign comes from the sign bit, so `-0.0`
/// and `-0.001` at 2 decimals both give `-0.00` (as in Python).
/// Non-finite values print as Python does: `nan`, `inf`, `-inf`
/// (`+nan` / `+inf` with [showPlus]).
String fmtFixed(
  double x,
  int decimals, {
  bool grouping = true,
  bool showPlus = false,
}) {
  if (decimals < 0) {
    throw ArgumentError.value(decimals, 'decimals', 'must be >= 0');
  }
  final bd = ByteData(8)..setFloat64(0, x, Endian.big);
  final hi = bd.getUint32(0, Endian.big);
  final lo = bd.getUint32(4, Endian.big);
  final negative = (hi & 0x80000000) != 0;
  final expBits = (hi >> 20) & 0x7ff;
  final frac = (BigInt.from(hi & 0xfffff) << 32) | BigInt.from(lo);

  if (expBits == 0x7ff) {
    if (frac != BigInt.zero) return showPlus ? '+nan' : 'nan';
    if (negative) return '-inf';
    return showPlus ? '+inf' : 'inf';
  }

  final BigInt m;
  final int e;
  if (expBits == 0) {
    m = frac; // subnormal (or zero)
    e = -1074;
  } else {
    m = frac | (BigInt.one << 52);
    e = expBits - 1075;
  }

  // n = roundHalfEven(m * 2^e * 10^decimals)
  final scaled = m * BigInt.from(10).pow(decimals);
  final BigInt n;
  if (e >= 0) {
    n = scaled << e;
  } else {
    final den = BigInt.one << -e;
    final q = scaled ~/ den;
    final r = scaled - q * den;
    final twice = r << 1;
    final c = twice.compareTo(den);
    if (c > 0 || (c == 0 && q.isOdd)) {
      n = q + BigInt.one;
    } else {
      n = q;
    }
  }

  var digits = n.toString();
  if (digits.length < decimals + 1) {
    digits = digits.padLeft(decimals + 1, '0');
  }
  var intPart = digits.substring(0, digits.length - decimals);
  final fracPart = digits.substring(digits.length - decimals);
  if (grouping) intPart = _groupThousands(intPart);

  final sign = negative ? '-' : (showPlus ? '+' : '');
  return decimals > 0 ? '$sign$intPart.$fracPart' : '$sign$intPart';
}

String _groupThousands(String digits) {
  final buf = StringBuffer();
  final first = digits.length % 3;
  if (first > 0) buf.write(digits.substring(0, first));
  for (var i = first; i < digits.length; i += 3) {
    if (buf.isNotEmpty) buf.write(',');
    buf.write(digits.substring(i, i + 3));
  }
  return buf.toString();
}

/// `f"{x:.{significant}g}"` (Python `g` presentation, e.g. `:g`, `:.12g`, `:.3g`).
String fmtG(double x, {int significant = 6}) {
  throw UnimplementedError('fmtG is not ported yet');
}

/// Python `round(x)` (banker's rounding: `round(2.5) == 2`, `round(-2.5) == -2`).
/// Dart's `double.round()` rounds half away from zero, so it must NOT be used.
///
/// Python returns an `int`, so a zero result is always `+0.0` here, and
/// non-finite input throws (Python: `ValueError` for NaN, `OverflowError`
/// for infinity).
double pyRound(double x) {
  if (x.isNaN) {
    throw ArgumentError.value(x, 'x', 'cannot convert float NaN to integer');
  }
  if (x.isInfinite) {
    throw UnsupportedError('cannot convert float infinity to integer');
  }
  // |x| >= 2^52: every double is already an integer.
  if (x.abs() >= 4503599627370496.0) return x;
  final f = x.floorToDouble();
  final diff = x - f; // exact
  final double r;
  if (diff < 0.5) {
    r = f;
  } else if (diff > 0.5) {
    r = f + 1;
  } else {
    r = f % 2 == 0 ? f : f + 1;
  }
  return r == 0 ? 0.0 : r;
}
