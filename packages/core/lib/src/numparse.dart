/// Parses a user-typed number.
///
/// Contract (see `golden/parse.json`):
/// * blank input -> `null`
/// * junk -> throws [FormatException]
/// * accepts Persian/Arabic digits and separators (`۱٬۲۳۴٫۵`), thousands
///   separators, a leading currency sign, a trailing `%`, unicode minus/en-dash,
///   exponent (`1e3`), and `k` / `m` / `b` suffixes (`2.5k`, `1.2m`, `3B`).
/// * `nan`, `inf`, `1e999`, `0x10`, `1..2`, `--1`, `12kk` are errors.
///
/// Port of the (patched) Python `parse()`, step by step. Dart's `double.parse`
/// only knows ASCII digits, so every Unicode decimal digit (`Nd`) is mapped to
/// ASCII before matching, which is what Python's `\d` and `float()` accept.
double? parseNumber(String input) {
  // 1. unicode minus / en dash -> '-'; drop all whitespace (Python's `\s`).
  // 2. drop ',' and U+066C; U+066B -> '.'; drop '%', U+066A and '$'.
  final cps = <int>[];
  for (final c in input.runes) {
    if (_isPySpace(c)) continue;
    switch (c) {
      case 0x2212 || 0x2013:
        cps.add(0x2d);
      case 0x2c || 0x66c || 0x25 || 0x66a || 0x24:
        break;
      case 0x66b:
        cps.add(0x2e);
      default:
        cps.add(c);
    }
  }
  // 3. blank -> null
  if (cps.isEmpty) return null;

  // 4. `len > 1` and the last char lower-cases to k / m / b.
  var mult = 1.0;
  if (cps.length > 1) {
    final m = _suffixMultiplier(cps.last);
    if (m != null) {
      mult = m;
      cps.removeLast();
    }
  }

  // 5. Unicode digits -> ASCII, then fullmatch.
  final s = String.fromCharCodes(cps.map(_asciiDigit));
  if (!_numRe.hasMatch(s)) throw FormatException('Invalid number', input);

  // 6. float(s) * mult; non-finite is an error.
  final x = double.parse(s) * mult;
  if (!x.isFinite) throw FormatException('Number out of range', input);
  return x;
}

final RegExp _numRe = RegExp(r'^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$');

/// Python `str.isspace()` / regex `\s` (Unicode 15). Note U+FEFF, U+200B and
/// U+180E are NOT whitespace.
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

/// `_SUFFIX[s[-1].lower()]`: the only code points whose `lower()` is
/// `k` / `m` / `b` are `Kk` (and U+212A KELVIN SIGN), `Mm`, `Bb`.
double? _suffixMultiplier(int c) => switch (c) {
      0x4b || 0x6b || 0x212a => 1e3,
      0x4d || 0x6d => 1e6,
      0x42 || 0x62 => 1e9,
      _ => null,
    };

/// Maps a Unicode decimal digit (category `Nd`) to its ASCII digit; any other
/// code point is returned unchanged.
int _asciiDigit(int c) {
  if (c < 0x80) return c;
  for (final s in _ndZeros) {
    if (c >= s && c < s + 10) return 0x30 + (c - s);
  }
  return c;
}

/// First code point (digit zero) of every non-ASCII `Nd` run of ten digits
/// (Unicode 15.0 / 15.1, the version of the golden vectors).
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
