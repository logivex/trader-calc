import 'dart:async';

import 'package:flutter/foundation.dart'
    show ErrorDescription, FlutterError, FlutterErrorDetails;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../journal/journal_form.dart';
import '../scientific/sci_controller.dart';
import '../settings/app_settings.dart';
import 'calc_evaluation.dart';
import 'calc_inputs_storage.dart';
import 'calc_runner.dart';
import 'calc_spec.dart';

/// What the inputs of one calculator show, by input key. It lives for the
/// whole session, so switching calculators keeps what was typed, and every
/// change is saved, so the next start shows the same inputs (Python keeps
/// the pages alive and saves `STORE["inputs"]`; see `calc_inputs_storage`).
class CalcInputsController extends FamilyNotifier<Map<String, String>, String> {
  late CalcSpec _spec;

  @override
  Map<String, String> build(String arg) {
    final spec = screenSpecs[arg];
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
    for (final id in screenSpecs.keys) {
      ref.read(calcInputsProvider(id).notifier).retarget(old, next);
    }
    ref.read(journalFormProvider.notifier).retarget(old, next);
  });
});

/// Python `App.reset_all`, the calculator part: puts every calculator back to
/// its defaults, also those not opened yet, and saves that; the scientific
/// expression is emptied too. Language, theme, the defaults themselves and the
/// scientific history are not touched.
final resetAllInputsProvider = Provider<void Function()>((ref) {
  return () {
    for (final id in screenSpecs.keys) {
      ref.read(calcInputsProvider(id).notifier).clear();
    }
    ref.read(sciProvider.notifier).clear();
    // The form only; logged trades stay (Python `reset_all`).
    ref.read(journalFormProvider.notifier).reset();
  };
});

/// Python `after_safe(self, 220, ...)`: how long a heavy calculation
/// (`CalcSpec.slow`) waits after the last change of an input.
const Duration slowDebounce = Duration(milliseconds: 220);

/// The live result of a heavy calculation (`CalcSpec.slow`, the Monte Carlo
/// simulator). Python runs it on the UI thread after a 220 ms pause; here it
/// also runs off the UI thread:
///
/// * opening the screen runs at once (Python `_compute` at the end of the
///   constructor); a change of an input waits [slowDebounce], and every
///   further change restarts the wait;
/// * as soon as an input changes, the result of the old inputs is gone and
///   the state is `calculating` (stale numbers are never shown, docs/DESIGN.md
///   section 8); a change that makes the inputs invalid or incomplete blanks
///   it at once, with no run;
/// * a run that finishes after the inputs changed again, or after this
///   provider was disposed, is discarded (every change counts a generation).
class SlowCalcController extends FamilyNotifier<CalcEvaluation, String> {
  late CalcSpec _spec;
  Timer? _timer;
  int _generation = 0;

  @override
  CalcEvaluation build(String arg) {
    final spec = screenSpecs[arg];
    if (spec == null || !spec.slow) {
      throw ArgumentError.value(arg, 'arg', 'calculator is not a slow spec');
    }
    _spec = spec;
    ref.onDispose(() {
      _timer?.cancel();
      // Whatever is still running belongs to a provider that is gone.
      _generation++;
    });
    // Only listens (never watches): a change of an input must not rebuild
    // this notifier, it counts a generation and restarts the debounce.
    ref.listen<Map<String, String>>(
      calcInputsProvider(arg),
      (_, next) => _inputsChanged(next),
    );
    final first = _prepare(ref.read(calcInputsProvider(arg)));
    if (!first.ready) return _blank(first);
    final generation = ++_generation;
    scheduleMicrotask(() => _run(generation, first.values));
    return const CalcEvaluation(calculating: true);
  }

  CalcPreparation _prepare(Map<String, String> texts) =>
      prepareCalc(_spec, texts, ref.read(calcDefaultsProvider));

  CalcEvaluation _blank(CalcPreparation p) =>
      CalcEvaluation(invalid: p.invalid, missing: p.missing);

  void _inputsChanged(Map<String, String> texts) {
    _timer?.cancel();
    final generation = ++_generation;
    final prepared = _prepare(texts);
    if (!prepared.ready) {
      state = _blank(prepared);
      return;
    }
    state = const CalcEvaluation(calculating: true);
    _timer = Timer(slowDebounce, () => _run(generation, prepared.values));
  }

  Future<void> _run(int generation, Map<String, Object?> values) async {
    if (generation != _generation) return;
    final runner = ref.read(calcRunnerProvider);
    final settings = ref.read(calcDefaultsProvider);
    CalcOutcome outcome;
    try {
      outcome = await runner(_spec.id, values, settings);
    } catch (error, stack) {
      // The core already turns its own raises into CalcRaised; this is
      // anything else (a failed isolate). Report it, and show the generic
      // notice instead of a calculation that never ends.
      FlutterError.reportError(FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'trader calc',
        context:
            ErrorDescription('while running ${_spec.id} off the UI thread'),
      ));
      outcome = CalcRaised(error.runtimeType.toString());
    }
    // The inputs changed while it ran: this answer is out of date.
    if (generation != _generation) return;
    state = CalcEvaluation(outcome: outcome);
  }
}

final slowCalcProvider =
    NotifierProvider.family<SlowCalcController, CalcEvaluation, String>(
        SlowCalcController.new);

/// The live result of calculator [id]: recomputed whenever an input or a
/// calculator default changes, so a stale number is never shown. A heavy
/// calculation (`CalcSpec.slow`) comes from [slowCalcProvider] instead.
final calcEvaluationProvider = Provider.family<CalcEvaluation, String>((
  ref,
  id,
) {
  final spec = screenSpecs[id]!;
  if (spec.slow) return ref.watch(slowCalcProvider(id));
  return evaluateCalc(
    spec,
    ref.watch(calcInputsProvider(id)),
    ref.watch(calcDefaultsProvider),
  );
});
