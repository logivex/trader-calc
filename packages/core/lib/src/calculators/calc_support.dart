import '../format.dart';
import '../outcome.dart';

/// Thrown by [div] where the reference raises `ZeroDivisionError`.
/// `runCalculator` turns it into a [CalcRaised]. Internal: not exported.
class CalcRaise implements Exception {
  const CalcRaise(this.kind);

  final String kind;

  @override
  String toString() => 'CalcRaise($kind)';
}

/// Python float division: a zero divisor (also `-0.0`) raises
/// `ZeroDivisionError` instead of returning inf/nan.
double div(double a, double b) {
  if (b == 0) throw const CalcRaise('ZeroDivisionError');
  return a / b;
}

/// Python `direction(v)`: 1 for "Long" / "Up move", otherwise -1.
int direction(Map<String, Object?> v) {
  final side = v['side'];
  return side == 'Long' || side == 'Up move' ? 1 : -1;
}

/// [Tone] for Python `tone(x)`.
Tone toneFor(double x) => Tone.parse(toneOf(x));
