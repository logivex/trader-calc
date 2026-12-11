import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../settings/app_settings.dart';
import 'calc_evaluation.dart';
import 'calc_inputs_storage.dart';
import 'calc_spec.dart';

/// What the inputs of one calculator show, by input key. It lives for the
/// whole session, so switching calculators keeps what was typed, and every
/// change is saved, so the next start shows the same inputs (Python keeps
/// the pages alive and saves `STORE["inputs"]`; see `calc_inputs_storage`).
class CalcInputsController extends FamilyNotifier<Map<String, String>, String> {
  late CalcSpec _spec;

  @override
  Map<String, String> build(String arg) {
    final spec = calcSpecs[arg];
    if (spec == null) {
      throw ArgumentError.value(arg, 'arg', 'calculator has no screen spec');
    }
    _spec = spec;
    // Makes sure a changed default in Settings reaches this calculator.
    ref.read(calcInputsRetargetProvider);
    // Python `Page.restore`: the saved inputs on top of the defaults. Opening
    // a calculator writes nothing.
    return restoreCalcInputs(
      spec,
      ref.read(keyValueStoreProvider).readString(calcInputsKey(arg)),
      ref.read(calcDefaultsProvider),
    );
  }

  /// A field changed to [text].
  void set(String key, String text) {
    if (state[key] == text) return;
    _commit({...state, key: text});
  }

  /// Python `Page.clear`: every input back to its default.
  void clear() {
    _commit(_spec.initialTexts(ref.read(calcDefaultsProvider)));
  }

  /// A default in Settings changed from [old] to [next]: inputs that still
  /// hold the old default follow it (Python `Page.retarget`).
  void retarget(Settings old, Settings next) {
    final updated = retargetCalcInputs(_spec, state, old, next);
    if (updated != null) _commit(updated);
  }

  /// Shows [texts] and saves them (Python saves after every change).
  void _commit(Map<String, String> texts) {
    state = texts;
    unawaited(
      ref
          .read(keyValueStoreProvider)
          .writeString(calcInputsKey(_spec.id), encodeCalcInputs(_spec, texts)),
    );
  }
}

final calcInputsProvider =
    NotifierProvider.family<CalcInputsController, Map<String, String>, String>(
        CalcInputsController.new);

/// Python `App.defaults_changed`: when a default in Settings changes, every
/// calculator retargets, also those that were not opened in this session
/// (their saved inputs are updated). Without it a saved input that holds the
/// old default would still show it when its calculator opens.
///
/// The app root watches it and the first calculator that is built reads it,
/// so it lives for the whole session.
final calcInputsRetargetProvider = Provider<void>((ref) {
  ref.listen<Settings>(calcDefaultsProvider, (old, next) {
    if (old == null) return;
    for (final id in calcSpecs.keys) {
      ref.read(calcInputsProvider(id).notifier).retarget(old, next);
    }
  });
});

/// Python `App.reset_all`, the calculator part: puts every calculator back to
/// its defaults, also those not opened yet, and saves that. Language, theme
/// and the defaults themselves are not touched.
final resetAllInputsProvider = Provider<void Function()>((ref) {
  return () {
    for (final id in calcSpecs.keys) {
      ref.read(calcInputsProvider(id).notifier).clear();
    }
  };
});

/// The live result of calculator [id]: recomputed whenever an input or a
/// calculator default changes, so a stale number is never shown.
final calcEvaluationProvider = Provider.family<CalcEvaluation, String>(
  (ref, id) => evaluateCalc(
    calcSpecs[id]!,
    ref.watch(calcInputsProvider(id)),
    ref.watch(calcDefaultsProvider),
  ),
);
