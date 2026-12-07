import 'package:test/test.dart';
import 'package:trader_core/trader_core.dart';

import 'golden_util.dart';

void main() {
  final golden = loadGolden('mc') as Map<String, dynamic>;
  final ported = isPorted(() => MersenneTwister.keyFromSeed(0));

  group('MT19937 stream (golden/mc.json -> rng)', () {
    final rng = (golden['rng'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (final c in rng) {
      final seed = c['seed'] as int;
      test('seed $seed', () {
        final key = MersenneTwister.keyFromSeed(seed);
        expect(key, (c['key'] as List<dynamic>).cast<int>());
        final mt = MersenneTwister.fromKey(key);
        final first = (c['first'] as List<dynamic>).cast<double>();
        // The stream must match bit for bit.
        expect([for (var i = 0; i < first.length; i++) mt.nextDouble()], first);
      });
    }
  }, skip: ported ? false : 'MersenneTwister not ported yet');

  // Extra seeds (0, 2^31, 2^32-1, 2^32, 2^53, 1e15, 1e20, 2^63-1, 2^63, 2^64,
  // negatives). Besides `first` it checks two windows that straddle the 312 and
  // 624 double boundaries, where MT19937 regenerates its state.
  group('MT19937 stream (golden/extra/mc_extra.json -> rng)', () {
    final extra = loadGolden('extra/mc_extra') as Map<String, dynamic>;
    final rng = (extra['rng'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (final c in rng) {
      final seed = c['seed'] as num;
      test('seed $seed', () {
        final key = (c['key'] as List<dynamic>).cast<int>();
        // Seeds >= 2^63 are decoded as double by jsonDecode.
        // TODO(port): check keyFromSeed for them too (via BigInt.from) once
        // the seed API accepts them (phase 08).
        if (seed is int) expect(MersenneTwister.keyFromSeed(seed), key);
        final mt = MersenneTwister.fromKey(key);
        final first = (c['first'] as List<dynamic>).cast<double>();
        expect([for (var i = 0; i < first.length; i++) mt.nextDouble()], first);
        var pos = first.length;
        final windows =
            (c['windows'] as List<dynamic>).cast<Map<String, dynamic>>();
        for (final w in windows) {
          final from = w['from'] as int;
          final vals = (w['vals'] as List<dynamic>).cast<double>();
          while (pos < from) {
            mt.nextDouble();
            pos++;
          }
          expect([for (var i = 0; i < vals.length; i++) mt.nextDouble()], vals);
          pos += vals.length;
        }
      });
    }
  }, skip: ported ? false : 'MersenneTwister not ported yet');

  void checkRuns(String file, List<dynamic> runs) {
    for (var i = 0; i < runs.length; i++) {
      final c = runs[i] as Map<String, dynamic>;
      final a = c['args'] as Map<String, dynamic>;
      final seed = a['seed'] as num; // >= 2^63 is a double in the extras
      test('$file run #$i seed $seed n=${a['n']}', () {
        final key = (c['mt_key'] as List<dynamic>).cast<int>();
        expect(MersenneTwister.keyFromSeed(seed), key);
        final r = mcRun(
          (a['start'] as num).toDouble(),
          (a['w'] as num).toDouble(),
          (a['rr'] as num).toDouble(),
          (a['risk'] as num).toDouble(),
          (a['n'] as num).toInt(),
          (a['sims'] as num).toInt(),
          seed,
        );
        expect(r.idxs, (c['idxs'] as List<dynamic>).cast<int>());
        expectGolden(r.cols, c['cols']);
        expectGolden(r.finals, c['finals']);
        expectGolden(r.mdds, c['mdds']);
      });
    }
  }

  group('mcRun (golden/mc.json -> runs)', () {
    checkRuns('mc', golden['runs'] as List<dynamic>);
  }, skip: ported ? false : 'MersenneTwister not ported yet');

  group('mcRun (golden/extra/mc_extra.json -> runs)', () {
    final extra = loadGolden('extra/mc_extra') as Map<String, dynamic>;
    checkRuns('extra', extra['runs'] as List<dynamic>);
  }, skip: ported ? false : 'MersenneTwister not ported yet');

  // golden/mc_full.json is c_mc end to end. The part that depends on mcRun is
  // ctx.mc (idxs and the 5/25/50/75/95 percentile bands of every column); the
  // result cards, labels and verdict belong to the c_mc calculator (phase 18).
  group('mcRun feeds c_mc (golden/mc_full.json -> ctx.mc)', () {
    final full =
        (loadGolden('mc_full') as List<dynamic>).cast<Map<String, dynamic>>();
    for (var i = 0; i < full.length; i++) {
      final c = full[i];
      if (c['out'] is! List) continue; // validation messages: phase 18
      final v = c['in'] as Map<String, dynamic>;
      test('#$i seed ${v['seed']}', () {
        final r = mcRun(
          (v['start'] as num).toDouble(),
          (v['wr'] as num).toDouble() / 100,
          (v['rr'] as num).toDouble(),
          (v['risk'] as num).toDouble() / 100,
          (v['n'] as num).toInt(),
          (v['sims'] as num).toInt(),
          ((v['seed'] as num?) ?? 0).toInt(), // int(v["seed"] or 0)
        );
        final mc =
            (c['ctx'] as Map<String, dynamic>)['mc'] as Map<String, dynamic>;
        expect(r.idxs, (mc['idxs'] as List<dynamic>).cast<int>());
        final bands = mc['bands'] as Map<String, dynamic>;
        for (final p in const [5, 25, 50, 75, 95]) {
          expectGolden([
            for (final col in r.cols) pctl([...col]..sort(), p.toDouble())
          ], bands['$p']);
        }
      });
    }
  }, skip: ported ? false : 'MersenneTwister not ported yet');

  // c_mc end to end: cells, tones, labels, verdict and ctx.mc of every case of
  // golden/mc_full.json, plus the WP7 check that each text has a Msg whose
  // English rendering equals the golden string.
  group('c_mc (golden/mc_full.json)', () {
    final full =
        (loadGolden('mc_full') as List<dynamic>).cast<Map<String, dynamic>>();
    for (var i = 0; i < full.length; i++) {
      final c = full[i];
      final v = normalizeInput(c['in'] as Map<String, dynamic>);
      test('case $i seed ${v['seed']}', () {
        final o = runMonteCarlo(v, const Settings());
        switch (o) {
          case CalcCells(
              :final cells,
              :final ctx,
              :final verdictMsg,
              :final labelMsgs
            ):
            expectGolden({
              'out': [
                for (final cell in cells) [cell.text, cell.tone.name],
              ],
              'ctx': ctx,
            }, {
              'out': c['out'],
              'ctx': c['ctx'],
            });
            for (final cell in cells) {
              if (cell.msg != null) expect(cell.msg!.en, cell.text);
            }
            final gctx = c['ctx'] as Map<String, dynamic>;
            expect(verdictMsg!.en, (gctx['verdict'] as List)[0]);
            final labels = gctx['labels'] as List;
            expect(labelMsgs.length, labels.length);
            for (var j = 0; j < labels.length; j++) {
              if (labels[j] == null) {
                expect(labelMsgs[j], isNull);
              } else {
                expect(labelMsgs[j]!.en, labels[j]);
              }
            }
          case CalcMessage(:final message, :final msg):
            expect(message, c['out']);
            expect(msg, isNotNull);
            expect(msg!.en, message);
          case CalcRaised(:final kind):
            expect(c['raised'], kind);
        }
      });
    }
  }, skip: ported ? false : 'MersenneTwister not ported yet');
}
