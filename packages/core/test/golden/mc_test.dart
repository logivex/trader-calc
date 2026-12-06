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

  // TODO(port): `runs` (mc_run) and golden/mc_full.json (c_mc end to end):
  // implement mcRun in stats.dart, then add tests here comparing idxs, cols,
  // finals and mdds with goldenDiff (rel 1e-12). Do the same for the 49 `runs`
  // of golden/extra/mc_extra.json (`args.seed` >= 2^63 is a double there).
}
