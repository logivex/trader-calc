import 'dart:math' as math;

import 'format.dart';

/// Scientific-calculator evaluator (`golden/expression.json`).
///
/// Supported by the reference: `+ - * / ^ ! %`, implicit multiplication
/// (`2(3)`, `2pi`), functions (`sin cos tan asin acos atan ln log log2 exp abs
/// cbrt floor ceil round sqrt √`), constants (`pi π e tau ans`), `mod`,
/// Persian/Arabic digits, `×` `÷` `**`. `%` is context-sensitive
/// (`200+10%` = 220, `10%` = 0.1). Angles in DEG or RAD.
class CalcError implements Exception {
  CalcError(this.message);

  /// One of the 10 messages of the reference: `Empty`, `Syntax error`,
  /// `Undefined`, `Cannot divide by zero`, `Result too large`,
  /// `Unknown name: <x>`, `Factorial needs a whole number >= 0`,
  /// `Invalid power`, `Invalid input`, `Expression too complex`.
  final String message;

  @override
  String toString() => message;
}

/// Maximum number of nested parser-method invocations (frames of `expr`,
/// `term`, `unary`, `power`, `postfix`, `primary`) before
/// `CalcError('Expression too complex')`.
///
/// The reference hits CPython's recursion limit (1000 frames minus the few
/// frames of its callers), which is about 163 nested `(` (6 frames each), 245
/// chained `sin ` (4 frames each) and 975 chained unary signs (1 frame each).
/// 980 reproduces those figures; the extra vectors pin 120 ok / 200 error
/// brackets, 100 ok / 400 error `sin ` chains and 500 ok / 2000 error unary
/// signs, all far from the boundary.
const int _maxDepth = 980;

/// Evaluates [expression]. Throws [CalcError].
///
/// Port of `calc_eval`: tokenise, auto-close brackets, parse, then round the
/// result to 15 significant digits.
///
/// The reference's `except (OverflowError, ValueError): Invalid input` guard
/// only ever fires for `int(x)` inside `_factorial`; that case is thrown
/// directly there. Everything else is checked explicitly (Dart's math
/// functions return `NaN` / `Infinity` where Python raises).
double calcEval(String expression, {required bool deg, double ans = 0}) {
  final tokens = _tokenize(expression);
  var depth = 0;
  for (final t in tokens) {
    if (t.isOp('(')) depth++;
    if (t.isOp(')')) depth--;
  }
  // auto-close open brackets
  for (var i = 0; i < depth; i++) {
    tokens.add(const _Tok('op', ')'));
  }
  final double r = _Parser(tokens, deg, ans).run();
  if (!r.isFinite) throw CalcError('Result too large');
  return double.parse(fmtG(r, significant: 15)); // float(f"{r:.15g}")
}

/// Display format of a result (`fmt_calc` in the reference).
///
/// `0` -> `0`; integer-valued and `abs < 1e15` -> grouped integer (`1,234`);
/// otherwise 12 significant digits, scientific form re-printed as
/// `mantissa + "e" + int(exponent)` (`7.25741561531e306`, `1e-5`), plain form
/// with the integer part regrouped.
///
/// Non-finite input: the reference raises (`int(inf)` -> `OverflowError`,
/// `int(nan)` -> `ValueError`), so this throws [ArgumentError]. `calcEval` can
/// return `Infinity` for one input class (`1.7976931348623157e308`, see
/// PORTING_STATUS), so callers must be ready for it.
String fmtCalc(double x) {
  if (x == 0) return '0';
  _requireFinite(x);
  if (x == x.truncateToDouble() && x.abs() < 1e15) {
    return _groupInt(x.toInt().toString());
  }
  final s = fmtG(x, significant: 12);
  final e = s.indexOf('e');
  if (e >= 0) {
    // f"{m}e{int(ex)}": int('+306') is 306, int('-05') is -5
    return '${s.substring(0, e)}e${int.parse(s.substring(e + 1))}';
  }
  final sign = s.startsWith('-') ? '-' : '';
  final body = sign.isEmpty ? s : s.substring(1);
  final dot = body.indexOf('.');
  final head = dot < 0 ? body : body.substring(0, dot);
  final tail = dot < 0 ? '' : body.substring(dot); // partition: dot + tail
  return '$sign${_groupInt(int.parse(head).toString())}$tail';
}

/// Full-precision copy format (`raw_calc` in the reference).
///
/// `0` -> `0`; integer-valued and `abs < 1e15` -> plain integer string;
/// otherwise `fmtG(x, 12)` ungrouped. Non-finite input throws [ArgumentError]
/// (see [fmtCalc]).
String rawCalc(double x) {
  if (x == 0) return '0';
  _requireFinite(x);
  return x == x.truncateToDouble() && x.abs() < 1e15
      ? x.toInt().toString()
      : fmtG(x, significant: 12);
}

void _requireFinite(double x) {
  if (!x.isFinite) {
    throw ArgumentError.value(x, 'x', 'not finite (the reference raises here)');
  }
}

/// `f"{n:,}"` for the decimal string of an integer (optional leading `-`).
String _groupInt(String s) {
  final neg = s.startsWith('-');
  final digits = neg ? s.substring(1) : s;
  final buf = StringBuffer(neg ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return buf.toString();
}

// ---------------------------------------------------------------- tokenizer

/// One token: `kind` is `'num'`, `'name'` or `'op'` (`null` = end of input,
/// the reference's `(None, None)`).
class _Tok {
  const _Tok(this.kind, this.s, [this.n = 0.0]);

  static const _Tok end = _Tok(null, null);

  final String? kind;
  final String? s;
  final double n;

  bool isOp(String ch) => kind == 'op' && s == ch;
  bool isName(String name) => kind == 'name' && s == name;
}

/// Python `str.isspace()` / regex `\s` / `str.strip()` (Unicode 15). Dart's
/// `trim()` differs (it strips U+FEFF, not U+001C-1F).
bool _isPySpace(int c) =>
    (c >= 0x09 && c <= 0x0d) ||
    (c >= 0x1c && c <= 0x20) ||
    c == 0x85 ||
    c == 0xa0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200a) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202f ||
    c == 0x205f ||
    c == 0x3000;

/// Value 0-9 of a Unicode decimal digit (`Nd`, what Python's `\d` and
/// `float()` accept), or -1.
int _digit(int c) {
  if (c >= 0x30 && c <= 0x39) return c - 0x30;
  if (c < 0x80) return -1;
  for (final s in _ndZeros) {
    if (c >= s && c < s + 10) return c - s;
  }
  return -1;
}

bool _isLatin(int c) =>
    (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a) || c == 0x5f;

/// Port of `tokenize`. The normalisation order is part of the contract.
List<_Tok> _tokenize(String input) {
  final text = input
      .replaceAll('**', '^')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('\u2212', '-')
      .replaceAll('\u2013', '-')
      .replaceAll('π', ' pi ')
      .replaceAll('√', ' sqrt ')
      .replaceAll(',', '')
      .replaceAll('\u066c', '')
      .replaceAll('\u066b', '.')
      .replaceAll('\u066a', '%');
  final t = text.runes.toList();
  var a = 0;
  var b = t.length;
  while (a < b && _isPySpace(t[a])) {
    a++;
  }
  while (b > a && _isPySpace(t[b - 1])) {
    b--;
  }

  final out = <_Tok>[];
  var pos = a;
  while (pos < b) {
    // \s*
    while (pos < b && _isPySpace(t[pos])) {
      pos++;
    }
    if (pos >= b) break; // the reference's `if not m: break`
    final c = t[pos];

    // NUMBER = \d+\.?\d*(?:[eE][+-]?\d+)? | \.\d+(?:[eE][+-]?\d+)?
    final bool alt1 = _digit(c) >= 0;
    final bool alt2 =
        !alt1 && c == 0x2e && pos + 1 < b && _digit(t[pos + 1]) >= 0;
    if (alt1 || alt2) {
      final head = StringBuffer(); // integer digits
      final tail = StringBuffer(); // fraction digits
      var q = pos;
      if (alt1) {
        while (q < b && _digit(t[q]) >= 0) {
          head.writeCharCode(0x30 + _digit(t[q]));
          q++;
        }
        if (q < b && t[q] == 0x2e) q++;
      } else {
        q++; // the '.'
      }
      while (q < b && _digit(t[q]) >= 0) {
        tail.writeCharCode(0x30 + _digit(t[q]));
        q++;
      }
      var exp = '';
      if (q < b && (t[q] == 0x65 || t[q] == 0x45)) {
        var r = q + 1;
        var sign = '';
        if (r < b && (t[r] == 0x2b || t[r] == 0x2d)) {
          sign = String.fromCharCode(t[r]);
          r++;
        }
        if (r < b && _digit(t[r]) >= 0) {
          final ed = StringBuffer();
          while (r < b && _digit(t[r]) >= 0) {
            ed.writeCharCode(0x30 + _digit(t[r]));
            r++;
          }
          exp = 'e$sign$ed';
          q = r;
        }
      }
      final h = head.isEmpty ? '0' : head.toString();
      final f = tail.isEmpty ? '' : '.$tail';
      out.add(_Tok('num', null, double.parse('$h$f$exp')));
      pos = q;
    } else if (_isLatin(c)) {
      var q = pos;
      while (q < b && _isLatin(t[q])) {
        q++;
      }
      // [A-Za-z_]+ only: ASCII lower-casing is exact.
      final name = String.fromCharCodes(t.sublist(pos, q)).toLowerCase();
      out.add(_Tok('name', name));
      pos = q;
    } else {
      out.add(_Tok('op', String.fromCharCode(c)));
      pos++;
    }
  }
  return out;
}

// ------------------------------------------------------------------- parser

const double _pi = math.pi;
const double _e = math.e;
const double _tau = 2 * math.pi; // math.tau

/// `_FUNCS` of the reference.
const Set<String> _funcs = {
  'sin',
  'cos',
  'tan',
  'asin',
  'acos',
  'atan',
  'ln',
  'log',
  'log2',
  'sqrt',
  'cbrt',
  'abs',
  'exp',
  'floor',
  'ceil',
  'round',
};

/// Python `_factorial` (`math.factorial` of a float argument).
///
/// Order as in the reference: `x < 0 or x != int(x)` -> message; then
/// `x > 170` -> `Result too large`. `int(x)` raises for `inf` (`OverflowError`)
/// and `NaN` (`ValueError`); `calc_eval` turns both into `Invalid input`, which
/// is thrown here directly. `-inf` is caught by `x < 0` first.
double _factorial(double x) {
  const msg = 'Factorial needs a whole number >= 0';
  if (x < 0) throw CalcError(msg);
  if (x.isNaN || x.isInfinite) throw CalcError('Invalid input');
  if (x != x.truncateToDouble()) throw CalcError(msg);
  if (x > 170) throw CalcError('Result too large');
  final n = x.toInt();
  var f = BigInt.one;
  for (var k = 2; k <= n; k++) {
    f *= BigInt.from(k);
  }
  return f.toDouble(); // float(math.factorial(n)): one correct rounding
}

/// `math.radians`: `x * (pi / 180.0)` (not `x * pi / 180`).
double _radians(double x) => x * (math.pi / 180.0);

/// `math.degrees`: `x * (180.0 / pi)`.
double _degrees(double x) => x * (180.0 / math.pi);

/// CPython's `math_1`: Python raises where Dart's `dart:math` returns `NaN` /
/// `Infinity`. `NaN` from a non-`NaN` argument is a domain error
/// (`ValueError` -> `Invalid input`); an infinite result from a finite argument
/// is `OverflowError` (`Result too large`) for [canOverflow] functions (`exp`)
/// and a `ValueError` (`Invalid input`) for the others.
double _m1(double Function(double) f, double x, {bool canOverflow = false}) {
  final r = f(x);
  if (r.isNaN && !x.isNaN) throw CalcError('Invalid input');
  if (r.isInfinite && x.isFinite) {
    throw CalcError(canOverflow ? 'Result too large' : 'Invalid input');
  }
  return r;
}

/// `math.log` / `log10` / `log2` argument handling (`m_log`, `m_log10`,
/// `m_log2`): `NaN` and `+inf` pass through, `x <= 0` (also `-inf`) is a
/// domain error.
double _logOf(double x, double Function(double) f) {
  if (x.isNaN || x == double.infinity) return x;
  if (x <= 0) throw CalcError('Invalid input');
  return f(x);
}

/// `math.log10`. `dart:math` has no `log10`, and `log(x) / ln10` gives
/// `2.9999999999999996` for 1000, so exact powers of ten are corrected: if `x`
/// is the double nearest to `10^n` the result is exactly `n`, like libm's
/// `log10`. (`double.parse('1e$n')` is the correctly rounded `10^n`; it equals
/// `pow(10, n)` where libm's `pow` is exact and is also right where it is not.)
double _log10(double x) {
  final r = math.log(x) / math.ln10;
  final n = r.roundToDouble();
  if (double.parse('1e${n.toInt()}') == x) return n;
  return r;
}

/// `math.log2`, same correction for exact powers of two.
double _log2(double x) {
  final r = math.log(x) / math.ln2;
  final n = r.roundToDouble();
  if (math.pow(2.0, n) == x) return n;
  return r;
}

/// `float(math.floor(v))` and friends: `math.floor(nan)` -> `ValueError`,
/// `math.floor(inf)` -> `OverflowError`; the integer conversion also drops the
/// sign of a zero (`ceil(-0.5)` is `0.0`, not `-0.0`).
double _intFloat(double v, double Function(double) f) {
  if (v.isNaN) throw CalcError('Invalid input');
  if (v.isInfinite) throw CalcError('Result too large');
  final r = f(v);
  return r == 0 ? 0.0 : r;
}

/// Python `x % y` for floats (floored, sign of the divisor), `y != 0`.
///
/// CPython `float_rem`: `fmod`, then shift by `y` when the signs differ; an
/// exact zero takes the sign of `y`. Dart's `%` is Euclidean, so it is not
/// used.
double _pyMod(double x, double y) {
  var m = (y.isInfinite && x.isFinite) ? x : x.remainder(y);
  if (m != 0) {
    if ((y < 0) != (m < 0)) m += y;
  } else {
    m = y < 0 ? -0.0 : 0.0;
  }
  return m;
}

/// C `fmod(fabs(x), 2.0) == 1.0` (CPython's `DOUBLE_IS_ODD_INTEGER`).
bool _isOddInteger(double x) => x.abs().remainder(2.0) == 1.0;

/// Python `a ** b` for floats, mapped to the reference's `_power`:
/// `ZeroDivisionError` -> `Cannot divide by zero`, `OverflowError` ->
/// `Result too large`, a complex result -> `Invalid power`.
///
/// Mirrors CPython's `float_pow` special-case order; Dart's `pow` would
/// silently return `NaN` / `Infinity` instead.
double _power(double a, double b) {
  if (b == 0) return 1.0;
  if (a.isNaN) return a;
  if (b.isNaN) return a == 1.0 ? 1.0 : b;
  if (b.isInfinite) {
    final av = a.abs();
    if (av == 1.0) return 1.0;
    if ((b > 0) == (av > 1.0)) return b.abs();
    return 0.0;
  }
  if (a.isInfinite) {
    final odd = _isOddInteger(b);
    if (b > 0) return odd ? a : a.abs();
    return odd ? (a < 0 ? -0.0 : 0.0) : 0.0;
  }
  if (a == 0) {
    if (b < 0) throw CalcError('Cannot divide by zero');
    return _isOddInteger(b) ? a : 0.0;
  }
  var av = a;
  var negate = false;
  if (a < 0) {
    if (b != b.floorToDouble()) {
      // Python returns a complex number; its pow overflows when |a| ** b does.
      if (math.pow(-a, b).isInfinite) throw CalcError('Result too large');
      throw CalcError('Invalid power');
    }
    negate = _isOddInteger(b);
    av = -a;
  }
  if (av == 1.0) return negate ? -1.0 : 1.0;
  final r = math.pow(av, b).toDouble();
  if (r.isInfinite) throw CalcError('Result too large');
  return negate ? -r : r;
}

/// Recursive-descent parser: `+ - * / mod ^ ! %`, functions, constants,
/// implicit multiplication. `200 + 10%` means 200 + 10% of 200 (like a pocket
/// calculator). Method names and flow are 1:1 with the reference's `_Parser`.
class _Parser {
  _Parser(this.t, this.deg, this.ans);

  final List<_Tok> t;
  final bool deg;
  final double ans;
  int i = 0;
  int _depth = 0;

  /// Stands in for CPython's `RecursionError` (see [_maxDepth]).
  void _enter() {
    if (++_depth > _maxDepth) throw CalcError('Expression too complex');
  }

  _Tok peek() => i < t.length ? t[i] : _Tok.end;

  _Tok take() {
    final tok = peek();
    i++;
    return tok;
  }

  void expect(String ch) {
    if (!take().isOp(ch)) throw CalcError('Syntax error');
  }

  double run() {
    if (t.isEmpty) throw CalcError('Empty');
    final v = expr();
    if (i < t.length) throw CalcError('Syntax error');
    return v;
  }

  double expr() {
    _enter();
    try {
      var v = term();
      while (peek().isOp('+') || peek().isOp('-')) {
        final op = take().s;
        var r = term();
        if (t[i - 1].isOp('%')) {
          r = v * r; // r is already divided by 100
        }
        v = op == '+' ? v + r : v - r;
      }
      return v;
    } finally {
      _depth--;
    }
  }

  double term() {
    _enter();
    try {
      var v = unary();
      while (true) {
        final tok = peek();
        if (tok.kind == 'op' && (tok.s == '*' || tok.s == '/')) {
          take();
          final r = unary();
          if (tok.s == '*') {
            v *= r;
          } else if (r == 0) {
            throw CalcError('Cannot divide by zero');
          } else {
            v /= r;
          }
        } else if (tok.isName('mod')) {
          take();
          final r = unary();
          if (r == 0) throw CalcError('Cannot divide by zero');
          v = _pyMod(v, r); // floored, like Python's %
        } else if (tok.kind == 'name' || tok.isOp('(')) {
          v *= unary(); // implicit multiplication: 2pi, 3(4+5), 2sin(30)
        } else {
          return v;
        }
      }
    } finally {
      _depth--;
    }
  }

  double unary() {
    _enter();
    try {
      final tok = peek();
      if (tok.isOp('-')) {
        take();
        return -unary();
      }
      if (tok.isOp('+')) {
        take();
        return unary();
      }
      return power();
    } finally {
      _depth--;
    }
  }

  double power() {
    _enter();
    try {
      final base = postfix();
      if (peek().isOp('^')) {
        take();
        return _power(base, unary()); // right-associative
      }
      return base;
    } finally {
      _depth--;
    }
  }

  double postfix() {
    _enter();
    try {
      var v = primary();
      while (true) {
        final tok = peek();
        if (tok.isOp('!')) {
          take();
          v = _factorial(v);
        } else if (tok.isOp('%')) {
          take();
          v /= 100;
        } else {
          return v;
        }
      }
    } finally {
      _depth--;
    }
  }

  double primary() {
    _enter();
    try {
      final tok = take();
      if (tok.kind == 'num') return tok.n;
      if (tok.kind == 'name') {
        final s = tok.s!;
        switch (s) {
          case 'pi':
            return _pi;
          case 'e':
            return _e;
          case 'tau':
            return _tau;
          case 'ans':
            return ans;
        }
        if (_funcs.contains(s)) {
          final double a;
          if (peek().isOp('(')) {
            take();
            a = expr();
            expect(')');
          } else {
            a = unary();
          }
          return call(s, a);
        }
        throw CalcError('Unknown name: $s');
      }
      if (tok.isOp('(')) {
        final v = expr();
        expect(')');
        return v;
      }
      throw CalcError('Syntax error');
    } finally {
      _depth--;
    }
  }

  /// Applies function [name] to [a] (DEG/RAD aware). Port of `_Parser.call`:
  /// Python's `ValueError` -> `Invalid input`, `OverflowError` -> `Result too
  /// large` (see [_m1]).
  double call(String name, double a) {
    if (name == 'sin' || name == 'cos' || name == 'tan') {
      if (name == 'tan' && deg) {
        final m = _pyMod(a - 90, 180); // floored %, as in Python
        final lo = (180 - m) < m ? 180 - m : m; // min(m, 180 - m)
        if (lo < 1e-9) throw CalcError('Undefined');
      }
      final x = deg ? _radians(a) : a;
      final r = switch (name) {
        'sin' => _m1(math.sin, x),
        'cos' => _m1(math.cos, x),
        _ => _m1(math.tan, x),
      };
      return r.abs() < 1e-14 ? 0.0 : r;
    }
    if (name == 'asin' || name == 'acos' || name == 'atan') {
      final r = switch (name) {
        'asin' => _m1(math.asin, a),
        'acos' => _m1(math.acos, a),
        _ => _m1(math.atan, a),
      };
      return deg ? _degrees(r) : r;
    }
    // _FUNC_MAP
    switch (name) {
      case 'ln':
        return _logOf(a, math.log);
      case 'log':
        return _logOf(a, _log10);
      case 'log2':
        return _logOf(a, _log2);
      case 'sqrt':
        return _m1(math.sqrt, a);
      case 'abs':
        return a.abs();
      case 'exp':
        return _m1(math.exp, a, canOverflow: true);
      case 'cbrt':
        {
          // copysign(abs(x) ** (1 / 3), x)
          final r = _power(a.abs(), 1 / 3);
          return a.isNegative ? -r.abs() : r.abs();
        }
      case 'floor':
        return _intFloat(a, (v) => v.floorToDouble());
      case 'ceil':
        return _intFloat(a, (v) => v.ceilToDouble());
      case 'round':
        return _intFloat(a + 0.5, (v) => v.floorToDouble()); // floor(x + 0.5)
    }
    throw StateError('unreachable: $name is in _funcs');
  }
}

/// First code point (digit zero) of every non-ASCII `Nd` run of ten digits
/// (Unicode 15.0 / 15.1). Same table as `numparse.dart`, whose copy is
/// library-private.
const List<int> _ndZeros = [
  0x660,
  0x6f0,
  0x7c0,
  0x966,
  0x9e6,
  0xa66,
  0xae6,
  0xb66,
  0xbe6,
  0xc66,
  0xce6,
  0xd66,
  0xde6,
  0xe50,
  0xed0,
  0xf20,
  0x1040,
  0x1090,
  0x17e0,
  0x1810,
  0x1946,
  0x19d0,
  0x1a80,
  0x1a90,
  0x1b50,
  0x1bb0,
  0x1c40,
  0x1c50,
  0xa620,
  0xa8d0,
  0xa900,
  0xa9d0,
  0xa9f0,
  0xaa50,
  0xabf0,
  0xff10,
  0x104a0,
  0x10d30,
  0x11066,
  0x110f0,
  0x11136,
  0x111d0,
  0x112f0,
  0x11450,
  0x114d0,
  0x11650,
  0x116c0,
  0x11730,
  0x118e0,
  0x11950,
  0x11c50,
  0x11d50,
  0x11da0,
  0x11f50,
  0x16a60,
  0x16ac0,
  0x16b50,
  0x1d7ce,
  0x1d7d8,
  0x1d7e2,
  0x1d7ec,
  0x1d7f6,
  0x1e140,
  0x1e2f0,
  0x1e4f0,
  0x1e950,
  0x1fbf0,
];
