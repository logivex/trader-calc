import 'dart:convert';

import 'package:test/test.dart';
import 'package:trader_core/trader_core.dart';

import 'golden_util.dart';

void main() {
  final cases =
      (loadGolden('expression') as List<dynamic>).cast<Map<String, dynamic>>();
  final extraDoc = loadGolden('extra/expression_extra') as Map<String, dynamic>;
  final extra =
      (extraDoc['cases'] as List<dynamic>).cast<Map<String, dynamic>>();
  final ported = isPorted(() => calcEval('1', deg: true));

  group('calcEval (golden/expression.json)', () {
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      final input = c['in'] as String;
      final deg = c['deg'] as bool;
      final ans = (c['ans'] as num).toDouble();
      test('#$i ${deg ? "DEG" : "RAD"} "$input"', () {
        if (c.containsKey('error')) {
          expect(
            () => calcEval(input, deg: deg, ans: ans),
            throwsA(isA<CalcError>()
                .having((e) => e.message, 'message', c['error'])),
          );
        } else {
          final v = calcEval(input, deg: deg, ans: ans);
          expectGolden(v, c['out']);
          expect(fmtCalc(v), c['fmt']);
          expect(rawCalc(v), c['raw']);
        }
      });
    }
  }, skip: ported ? false : 'calcEval not ported yet');

  // The extra cases also pin quirks of the reference. One of them: the final
  // float(f"{r:.15g}") can round a huge finite result up to inf, and then the
  // reference's own fmt_calc / raw_calc crash. The golden records that as
  // `fmt_raised` / `raw_raised`; there is nothing to compare for those two.
  group('calcEval (golden/extra/expression_extra.json)', () {
    for (var i = 0; i < extra.length; i++) {
      final c = extra[i];
      final input = c['in'] as String;
      final deg = c['deg'] as bool;
      final ans = (c['ans'] as num).toDouble();
      test('#$i ${deg ? "DEG" : "RAD"} ${_label(input)}', () {
        if (c.containsKey('error')) {
          expect(
            () => calcEval(input, deg: deg, ans: ans),
            throwsA(isA<CalcError>()
                .having((e) => e.message, 'message', c['error'])),
          );
        } else {
          final v = calcEval(input, deg: deg, ans: ans);
          expectGolden(v, c['out']);
          if (!c.containsKey('fmt_raised')) expect(fmtCalc(v), c['fmt']);
          if (!c.containsKey('raw_raised')) expect(rawCalc(v), c['raw']);
        }
      });
    }
  }, skip: ported ? false : 'calcEval not ported yet');
}

/// Test name for an input: JSON-escaped (invisible characters stay visible)
/// and cut to 60 code points.
String _label(String s) => jsonEncode(
    s.runes.length > 60 ? String.fromCharCodes(s.runes.take(60)) : s);
