import 'package:trader_core/trader_core.dart';

import 'calc_spec.dart';

/// What one run of a calculator screen produced (Python `Page._compute`).
class CalcEvaluation {
  const CalcEvaluation({
    this.invalid = const {},
    this.missing = const [],
    this.outcome,
  });

  /// Keys of the inputs whose text is not a number. Not empty: nothing ran
  /// (`page.invalid`).
  final Set<String> invalid;

  /// Keys of required inputs that are blank, in `requiredKeys` order. Not
  /// empty: nothing ran (`page.enter`).
  final List<String> missing;

  /// The core's answer; null when it did not run.
  final CalcOutcome? outcome;

  /// The result, or null for every other state (the results show dashes).
  CalcCells? get cells => switch (outcome) {
        final CalcCells c => c,
        _ => null,
      };
}

/// Same order as the Python `_compute`: parse every input, then
/// `page.invalid`, then `page.enter`, then run the core (a raise becomes
/// [CalcRaised], the Python `page.raised`). [texts] holds what each field
/// shows, by input key. Choices go to the core as their English option
/// strings; a number that is blank is `null`.
CalcEvaluation evaluateCalc(
  CalcSpec spec,
  Map<String, String> texts,
  Settings settings,
) {
  final values = <String, Object?>{};
  final invalid = <String>{};
  for (final f in spec.inputs) {
    // A field that has no text yet starts from its default (`@fee` resolved).
    final text = texts[f.key] ??
        (f is NumberInput
            ? resolveDefault(f.defaultText, settings)
            : f.defaultText);
    if (f is ChoiceInput) {
      values[f.key] = f.accepts(text) ? text : f.defaultText;
    } else {
      try {
        values[f.key] = parseNumber(text);
      } on FormatException {
        values[f.key] = null;
        invalid.add(f.key);
      }
    }
  }
  if (invalid.isNotEmpty) return CalcEvaluation(invalid: invalid);
  final missing = [
    for (final k in spec.requiredKeys)
      if (values[k] == null) k,
  ];
  if (missing.isNotEmpty) return CalcEvaluation(missing: missing);
  return CalcEvaluation(outcome: runCalculator(spec.id, values, settings));
}
