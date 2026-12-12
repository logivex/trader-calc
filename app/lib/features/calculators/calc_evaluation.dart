import 'package:trader_core/trader_core.dart';

import 'calc_spec.dart';

/// What one run of a calculator screen produced (Python `Page._compute`).
class CalcEvaluation {
  const CalcEvaluation({
    this.invalid = const {},
    this.missing = const [],
    this.outcome,
    this.calculating = false,
  });

  /// Keys of the inputs whose text is not a number. Not empty: nothing ran
  /// (`page.invalid`).
  final Set<String> invalid;

  /// Keys of required inputs that are blank, in `requiredKeys` order. Not
  /// empty: nothing ran (`page.enter`).
  final List<String> missing;

  /// The core's answer; null when it did not run.
  final CalcOutcome? outcome;

  /// A heavy calculation (`CalcSpec.slow`) is waiting for typing to pause or
  /// is running: there is no result yet, and the one before it is gone
  /// (docs/DESIGN.md section 8, Loading).
  final bool calculating;

  /// The result, or null for every other state (the results show dashes).
  CalcCells? get cells => switch (outcome) {
        final CalcCells c => c,
        _ => null,
      };
}

/// The inputs of a screen read the way the Python `_compute` reads them,
/// before the core runs.
class CalcPreparation {
  const CalcPreparation({
    this.invalid = const {},
    this.missing = const [],
    this.values = const {},
  });

  /// See [CalcEvaluation.invalid].
  final Set<String> invalid;

  /// See [CalcEvaluation.missing].
  final List<String> missing;

  /// The map for the core, by input key; empty unless [ready].
  final Map<String, Object?> values;

  /// Every input parses and every required input has a value.
  bool get ready => invalid.isEmpty && missing.isEmpty;
}

/// Python `_compute` up to the core call: parse all inputs, then the invalid
/// ones, then the missing required ones. [texts] holds what each field shows,
/// by input key. Choices go to the core as their English option strings; a
/// number that is blank is `null`.
CalcPreparation prepareCalc(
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
  if (invalid.isNotEmpty) return CalcPreparation(invalid: invalid);
  final missing = [
    for (final k in spec.requiredKeys)
      if (values[k] == null) k,
  ];
  if (missing.isNotEmpty) return CalcPreparation(missing: missing);
  return CalcPreparation(values: values);
}

/// Runs the core of screen [id]: `runMonteCarlo` for the simulator,
/// `runCalculator` for the 13 calculators (a raise becomes [CalcRaised], the
/// Python `page.raised`). Top level and free of state, so a background
/// isolate can run it.
CalcOutcome runCalcById(
  String id,
  Map<String, Object?> values,
  Settings settings,
) =>
    id == monteCarloId
        ? runMonteCarlo(values, settings)
        : runCalculator(id, values, settings);

/// Same order as the Python `_compute`: parse all inputs ([prepareCalc]),
/// `page.invalid`, then `page.enter`, then run the core ([runCalcById]).
CalcEvaluation evaluateCalc(
  CalcSpec spec,
  Map<String, String> texts,
  Settings settings,
) {
  final p = prepareCalc(spec, texts, settings);
  if (p.invalid.isNotEmpty) return CalcEvaluation(invalid: p.invalid);
  if (p.missing.isNotEmpty) return CalcEvaluation(missing: p.missing);
  return CalcEvaluation(outcome: runCalcById(spec.id, p.values, settings));
}
