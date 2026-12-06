import 'dart:convert';

import 'package:test/test.dart';
import 'package:trader_core/trader_core.dart';

import 'golden_util.dart';

void main() {
  final cases =
      (loadGolden('parse') as List<dynamic>).cast<Map<String, dynamic>>();
  final extraDoc = loadGolden('extra/parse_extra') as Map<String, dynamic>;
  final extra =
      (extraDoc['cases'] as List<dynamic>).cast<Map<String, dynamic>>();
  final ported = isPorted(() => parseNumber('1'));

  group('parseNumber (golden/parse.json)', () {
    for (final c in cases) {
      final input = c['in'] as String;
      test('"$input"', () {
        if (c.containsKey('error')) {
          expect(() => parseNumber(input), throwsFormatException);
        } else if (c['out'] == null) {
          expect(parseNumber(input), isNull);
        } else {
          expectGolden(parseNumber(input), c['out']);
        }
      });
    }
  }, skip: ported ? false : 'parseNumber not ported yet');

  group('parseNumber (golden/extra/parse_extra.json)', () {
    for (var i = 0; i < extra.length; i++) {
      final c = extra[i];
      final input = c['in'] as String;
      test('#$i ${_label(input)}', () {
        if (c.containsKey('error')) {
          expect(() => parseNumber(input), throwsFormatException);
        } else if (c['out'] == null) {
          expect(parseNumber(input), isNull);
        } else {
          expectGolden(parseNumber(input), c['out']);
        }
      });
    }
  }, skip: ported ? false : 'parseNumber not ported yet');
}

/// Test name for an input: JSON-escaped (invisible characters stay visible)
/// and cut to 60 code points.
String _label(String s) => jsonEncode(
    s.runes.length > 60 ? String.fromCharCodes(s.runes.take(60)) : s);
