import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import 'calc_evaluation.dart';

/// Runs the core of screen [id] for a heavy calculation (`CalcSpec.slow`).
/// The result is the same as [runCalcById]; only where it runs differs, so
/// tests can swap it for a runner they control.
typedef CalcRunner = Future<CalcOutcome> Function(
  String id,
  Map<String, Object?> values,
  Settings settings,
);

/// The runner of the app: [runCalcById] on a background isolate, so a
/// simulation never blocks the UI thread. The values, the settings and the
/// outcome are plain data, which isolates can send. Native targets only (no
/// isolates on the web), like the core's MT19937.
Future<CalcOutcome> runCalcOffThread(
  String id,
  Map<String, Object?> values,
  Settings settings,
) =>
    Isolate.run(() => runCalcById(id, values, settings));

final calcRunnerProvider = Provider<CalcRunner>((ref) => runCalcOffThread);
