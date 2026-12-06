import 'package:test/test.dart';
import 'package:trader_core/trader_core.dart';

void main() {
  // parseNumber hands the ASCII-mapped string to `double.parse`, so the Dart
  // parser must accept the same shapes as Python's `float()` for what the
  // regex lets through: a trailing dot and a missing integer part.
  group('double.parse behaves like Python float', () {
    test('"5." and ".5"', () {
      expect(double.parse('5.'), 5.0);
      expect(double.parse('.5'), 0.5);
      expect(double.parse('+.5e-3'), 0.0005);
      expect(double.parse('-5.E2'), -500.0);
    });

    test('parseNumber keeps those shapes', () {
      expect(parseNumber('5.'), 5.0);
      expect(parseNumber('.5'), 0.5);
      expect(parseNumber('۵.'), 5.0);
      expect(parseNumber('٫۵'), 0.5);
    });
  });
}
