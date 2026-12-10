import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../settings/app_settings.dart';
import 'calc_evaluation.dart';
import 'calc_spec.dart';

/// What the inputs of one calculator show, by input key. It lives for the
/// whole session, so switching calculators keeps what was typed (the Python
/// pages stay alive the same way). Settings are not persisted here.
class CalcInputsController extends FamilyNotifier<Map<String, String>, String> {
  late CalcSpec _spec;

  @override
  Map<String, String> build(String arg) {
    final spec = calcSpecs[arg];
    if (spec == null) {
      throw ArgumentError.value(arg, 'arg', 'calculator has no screen spec');
    }
    _spec = spec;
    // A default in Settings changed: inputs that still hold the old default
    // follow it (Python `Page.retarget`).
    ref.listen<Settings>(calcDefaultsProvider, (old, next) {
      if (old != null) _retarget(old, next);
    });
    return spec.initialTexts(ref.read(calcDefaultsProvider));
  }

  /// A field changed to [text].
  void set(String key, String text) {
    if (state[key] == text) return;
    state = {...state, key: text};
  }

  /// Python `Page.clear`: every input back to its default.
  void clear() {
    state = _spec.initialTexts(ref.read(calcDefaultsProvider));
  }

  void _retarget(Settings old, Settings next) {
    var updated = state;
    for (final f in _spec.inputs) {
      if (f is! NumberInput || !f.defaultText.startsWith('@')) continue;
      final was = resolveDefault(f.defaultText, old);
      final now = resolveDefault(f.defaultText, next);
      if (was != now && updated[f.key] == was) {
        updated = {...updated, f.key: now};
      }
    }
    if (!identical(updated, state)) state = updated;
  }
}

final calcInputsProvider =
    NotifierProvider.family<CalcInputsController, Map<String, String>, String>(
        CalcInputsController.new);

/// The live result of calculator [id]: recomputed whenever an input or a
/// calculator default changes, so a stale number is never shown.
final calcEvaluationProvider = Provider.family<CalcEvaluation, String>(
  (ref, id) => evaluateCalc(
    calcSpecs[id]!,
    ref.watch(calcInputsProvider(id)),
    ref.watch(calcDefaultsProvider),
  ),
);
