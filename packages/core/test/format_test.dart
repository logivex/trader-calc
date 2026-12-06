import 'package:test/test.dart';
import 'package:trader_core/trader_core.dart';

import 'golden/golden_util.dart';

/// Hand-checked against CPython 3.13 (`python3 -c 'print(f"{0.125:.2f}")'`, ...).
/// These are the edge cases where Python and JS/Dart-style formatting differ.
double _x(Object? v) => switch (v) {
      'NaN' => double.nan,
      'Infinity' => double.infinity,
      '-Infinity' => double.negativeInfinity,
      _ => (v as num).toDouble(),
    };

void main() {
  final ported = isPorted(() => fmtFixed(1, 2));

  group('Python-compatible formatting', () {
    test('fixed + grouping', () {
      expect(fmtFixed(1234.5, 2), '1,234.50');
      expect(fmtFixed(1234567.891, 2), '1,234,567.89');
      expect(fmtFixed(1234.5, 2, showPlus: true), '+1,234.50');
      expect(fmtFixed(1234.5, 2, grouping: false), '1234.50');
    });

    test('ties round half to even on the exact binary value', () {
      expect(fmtFixed(0.125, 2), '0.12');
      expect(fmtFixed(2.5, 0), '2');
    });

    test('negative zero keeps its sign', () {
      expect(fmtFixed(-0.0, 2), '-0.00');
      expect(fmtFixed(-0.001, 2), '-0.00');
    });

    test("pyRound is banker's rounding", () {
      expect(pyRound(2.5), 2);
      expect(pyRound(3.5), 4);
      expect(pyRound(-2.5), -2);
      expect(pyRound(0.5), 0);
    });
  }, skip: ported ? false : 'format helpers not ported yet');

  group('Python-compatible formatting (g)', () {
    test('%g presentation', () {
      expect(fmtG(1e-7), '1e-07');
      expect(fmtG(123456789.0), '1.23457e+08');
      expect(fmtG(100000.0), '100000');
      expect(fmtG(1e6), '1e+06');
      expect(fmtG(0.0001), '0.0001');
      expect(fmtG(0.00001), '1e-05');
      expect(fmtG(0.1 + 0.2, significant: 12), '0.3');
      expect(fmtG(1 / 3, significant: 3), '0.333');
      expect(fmtG(123456789012345678.0, significant: 12), '1.23456789012e+17');
    });
  }, skip: isPorted(() => fmtG(1)) ? false : 'fmtG not ported yet');

  // golden/extra/format_extra.json: one test per `fn`, all rows of that `fn`
  // inside it (thousands of rows; the first 10 mismatches are reported).
  final extraDoc = loadGolden('extra/format_extra') as Map<String, dynamic>;
  final extra =
      (extraDoc['cases'] as List<dynamic>).cast<Map<String, dynamic>>();

  void checkRows(String fn, String? Function(Map<String, dynamic>) diff) {
    test('format_extra: $fn rows', () {
      final bad = <String>[];
      for (final c in extra) {
        if (c['fn'] != fn) continue;
        final d = diff(c);
        if (d != null) bad.add(d);
      }
      expect(bad.take(10).toList(), isEmpty,
          reason: '${bad.length} rows differ');
    });
  }

  group('format_extra.json', () {
    checkRows('fixed', (c) {
      final got = fmtFixed(
        _x(c['x']),
        c['decimals'] as int,
        grouping: c['grouping'] as bool,
        showPlus: c['plus'] as bool,
      );
      return got == c['out'] ? null : '$c -> "$got"';
    });
  }, skip: ported ? false : 'fmtFixed not ported yet');

  group('format_extra.json (g)', () {
    checkRows('g', (c) {
      final got = fmtG(_x(c['x']), significant: c['significant'] as int);
      return got == c['out'] ? null : '$c -> "$got"';
    });
  }, skip: isPorted(() => fmtG(1)) ? false : 'fmtG not ported yet');

  group('format_extra.json (round)', () {
    checkRows('round', (c) {
      final got = pyRound(_x(c['x']));
      return got == (c['out'] as num).toDouble() ? null : '$c -> $got';
    });
  }, skip: isPorted(() => pyRound(1)) ? false : 'pyRound not ported yet');

  group('format_extra.json (helpers)', () {
    String? str(Map<String, dynamic> c, String Function(double) f) {
      final got = f(_x(c['x']));
      return got == c['out'] ? null : '$c -> "$got"';
    }

    checkRows('num', (c) => str(c, fmtNum));
    checkRows('ax', (c) => str(c, fmtAxis));
    checkRows('dflt', (c) => str(c, fmtDefault));
    checkRows('money', (c) => str(c, fmtMoney));
    checkRows('smoney', (c) => str(c, fmtSMoney));
    checkRows('pct', (c) => str(c, fmtPct));
    checkRows('tone', (c) => str(c, toneOf));
  });
}
