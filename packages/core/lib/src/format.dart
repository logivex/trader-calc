/// Python-compatible number formatting.
///
/// This is the riskiest part of the port: do NOT use `intl` or
/// `toStringAsFixed` for it. Python formats the exact binary value and rounds
/// ties to even; JS/Dart-style `toStringAsFixed` can differ on ties such as
/// `0.125`. These functions must match the golden strings exactly.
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
///
/// Exact: rounds the binary value to `significant` digits (half-to-even) with
/// `BigInt` arithmetic only. Scientific form when the exponent is `< -4` or
/// `>= significant`; trailing zeros are stripped; the exponent has at least
/// two digits. `0` precision means 1. Non-finite: `nan`, `inf`, `-inf`.
String fmtG(double x, {int significant = 6}) {
  final p = significant == 0 ? 1 : significant;
  if (p < 0) {
    throw ArgumentError.value(significant, 'significant', 'must be >= 0');
  }
  final bd = ByteData(8)..setFloat64(0, x, Endian.big);
  final hi = bd.getUint32(0, Endian.big);
  final lo = bd.getUint32(4, Endian.big);
  final negative = (hi & 0x80000000) != 0;
  final expBits = (hi >> 20) & 0x7ff;
  final frac = (BigInt.from(hi & 0xfffff) << 32) | BigInt.from(lo);

  if (expBits == 0x7ff) {
    if (frac != BigInt.zero) return 'nan';
    return negative ? '-inf' : 'inf';
  }
  final sign = negative ? '-' : '';
  if (expBits == 0 && frac == BigInt.zero) return '${sign}0';

  final BigInt m;
  final int e;
  if (expBits == 0) {
    m = frac;
    e = -1074;
  } else {
    m = frac | (BigInt.one << 52);
    e = expBits - 1075;
  }
  // |x| = num / den
  final BigInt num;
  final BigInt den;
  if (e >= 0) {
    num = m << e;
    den = BigInt.one;
  } else {
    num = m;
    den = BigInt.one << -e;
  }

  // Exact decimal exponent: 10^exp10 <= |x| < 10^(exp10 + 1).
  var exp10 = ((num.bitLength - den.bitLength) * 30103) ~/ 100000;
  while (_cmpPow10(num, den, exp10 + 1) >= 0) {
    exp10++;
  }
  while (_cmpPow10(num, den, exp10) < 0) {
    exp10--;
  }

  // n = roundHalfEven(|x| * 10^(p - 1 - exp10)), which has p digits
  // (or p + 1 when rounding carries to the next power of ten).
  final shift = p - 1 - exp10;
  final BigInt n;
  if (shift >= 0) {
    n = _divRoundHalfEven(num * BigInt.from(10).pow(shift), den);
  } else {
    n = _divRoundHalfEven(num, den * BigInt.from(10).pow(-shift));
  }
  var digits = n.toString();
  if (digits.length > p) {
    digits = digits.substring(0, p); // carry: 10...0, drop the extra zero
    exp10++;
  }

  if (exp10 < -4 || exp10 >= p) {
    final rest = _stripTrailingZeros(digits.substring(1));
    final mantissa = rest.isEmpty ? digits[0] : '${digits[0]}.$rest';
    final ae = exp10.abs();
    final expDigits = ae < 10 ? '0$ae' : '$ae';
    return '$sign${mantissa}e${exp10 < 0 ? '-' : '+'}$expDigits';
  }
  if (exp10 >= 0) {
    final intPart = digits.substring(0, exp10 + 1);
    final rest = _stripTrailingZeros(digits.substring(exp10 + 1));
    return rest.isEmpty ? '$sign$intPart' : '$sign$intPart.$rest';
  }
  final rest = _stripTrailingZeros('${'0' * (-exp10 - 1)}$digits');
  return '${sign}0.$rest';
}

/// Compares `num / den` with `10^k` (exact).
int _cmpPow10(BigInt num, BigInt den, int k) {
  if (k >= 0) return num.compareTo(den * BigInt.from(10).pow(k));
  return (num * BigInt.from(10).pow(-k)).compareTo(den);
}

/// `num / den` rounded half-to-even (both positive).
BigInt _divRoundHalfEven(BigInt num, BigInt den) {
  final q = num ~/ den;
  final c = ((num - q * den) << 1).compareTo(den);
  if (c > 0 || (c == 0 && q.isOdd)) return q + BigInt.one;
  return q;
}

String _stripTrailingZeros(String s) {
  var end = s.length;
  while (end > 0 && s.codeUnitAt(end - 1) == 0x30) {
    end--;
  }
  return s.substring(0, end);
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

/// Python `money(x)`: `f"{x:,.2f}"`.
String fmtMoney(double x) => fmtFixed(x, 2);

/// Python `smoney(x)`: `f"{x:+,.2f}"`.
String fmtSMoney(double x) => fmtFixed(x, 2, showPlus: true);

/// Python `pct(x)`: `f"{x:+,.2f}%"`.
String fmtPct(double x) => '${fmtFixed(x, 2, showPlus: true)}%';

/// Python `num(x)`: adaptive precision, then string surgery
/// (`s.rstrip("0").rstrip(".")` when `s` contains a `.`).
String fmtNum(double x) {
  final a = x.abs();
  final s = a >= 1000
      ? fmtFixed(x, 2)
      : a >= 1
          ? fmtFixed(x, 4)
          : fmtFixed(x, 8, grouping: false);
  if (!s.contains('.')) return s;
  var end = s.length;
  while (end > 0 && s.codeUnitAt(end - 1) == 0x30) {
    end--;
  }
  while (end > 0 && s.codeUnitAt(end - 1) == 0x2e) {
    end--;
  }
  return s.substring(0, end);
}

/// Python `ax(x)`: compact axis label.
String fmtAxis(double x) {
  final a = x.abs();
  if (a >= 1e9) return '${fmtG(x / 1e9, significant: 3)}B';
  if (a >= 1e6) return '${fmtG(x / 1e6, significant: 3)}M';
  if (a >= 1e4) return '${fmtG(x / 1e3, significant: 3)}K';
  return fmtNum(x);
}

/// Python `dflt(x)`: `f"{x:g}"`.
String fmtDefault(double x) => fmtG(x);

/// Python `tone(x)`: `pos` if `x > 0`, `neg` if `x < 0`, else `neu`
/// (NaN and `-0.0` are `neu`).
String toneOf(double x) => x > 0
    ? 'pos'
    : x < 0
        ? 'neg'
        : 'neu';
