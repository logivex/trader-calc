import 'dart:convert';

import 'package:trader_core/trader_core.dart';

import 'calc_spec.dart';

/// How the inputs of a calculator are saved: pure functions, no providers.
/// The Python app keeps `STORE["inputs"][page name]` (`Page.snapshot` and
/// `Page.restore`); here every calculator has one JSON object of text by
/// input key under its own key of the key-value store.

/// Key of the saved inputs of calculator [id] in the key-value store.
String calcInputsKey(String id) => 'inputs_$id';

/// Python `Page.snapshot`: what every input shows, as one JSON object in
/// screen order. Numbers are saved as typed, choices as their option value.
String encodeCalcInputs(CalcSpec spec, Map<String, String> texts) =>
    jsonEncode({for (final f in spec.inputs) f.key: texts[f.key] ?? ''});

/// Python `Page.restore` on top of a fresh page: every input starts from its
/// default (with [defaults] for `@fee` style ones) and a saved text replaces
/// it when it is a string for a known input. A saved choice that is not one
/// of the options keeps the default. A missing, empty, damaged or foreign
/// [saved] value is ignored as a whole or per input, so a bad store never
/// stops a calculator from opening.
Map<String, String> restoreCalcInputs(
  CalcSpec spec,
  String? saved,
  Settings defaults,
) {
  final texts = spec.initialTexts(defaults);
  if (saved == null || saved.isEmpty) return texts;
  final Object? data;
  try {
    data = jsonDecode(saved);
  } on FormatException {
    return texts;
  }
  if (data is! Map<String, dynamic>) return texts;
  for (final f in spec.inputs) {
    final value = data[f.key];
    if (value is! String) continue;
    if (f is ChoiceInput && !f.accepts(value)) continue;
    texts[f.key] = value;
  }
  return texts;
}

/// Python `Page.retarget` for all four defaults at once: a default in
/// Settings changed from [old] to [next], so an input whose default follows
/// it (`@fee` style) and still holds the old default text takes the new one.
/// An input the user changed (any other text, also a blank one) is left
/// alone, and so is an input whose default did not change.
///
/// Returns the new texts, or null when nothing changed.
Map<String, String>? retargetCalcInputs(
  CalcSpec spec,
  Map<String, String> texts,
  Settings old,
  Settings next,
) {
  Map<String, String>? updated;
  for (final f in spec.inputs) {
    if (f is! NumberInput || !f.defaultText.startsWith('@')) continue;
    final was = resolveDefault(f.defaultText, old);
    final now = resolveDefault(f.defaultText, next);
    final current = updated ?? texts;
    if (was != now && current[f.key] == was) {
      updated = {...current, f.key: now};
    }
  }
  return updated;
}
