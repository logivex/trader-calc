import 'package:test/test.dart';
import 'package:trader_core/trader_core.dart';

import 'golden_util.dart';

void main() {
  final golden = loadGolden('stats') as Map<String, dynamic>;
  final ported = isPorted(() => pctl(const [1.0], 50));

  group('pctl (golden/stats.json)', () {
    final cases =
        (golden['pctl'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      test('#$i p=${c['p']}', () {
        final vals = [
          for (final v in c['vals'] as List<dynamic>) (v as num).toDouble()
        ]..sort();
        expectGolden(pctl(vals, (c['p'] as num).toDouble()), c['out']);
      });
    }
  }, skip: ported ? false : 'pctl not ported yet');

  group('pStreak (golden/stats.json)', () {
    final cases =
        (golden['p_streak'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      test('#$i q=${c['q']} k=${c['k']} n=${c['n']}', () {
        expectGolden(
          pStreak((c['q'] as num).toDouble(), c['k'] as int, c['n'] as int),
          c['out'],
        );
      });
    }
  }, skip: ported ? false : 'pStreak not ported yet');

  group('tradeResult (golden/stats.json)', () {
    final cases =
        (golden['trade_result'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      test('#$i ${c['side']}', () {
        final r = tradeResult(
          c['side'] as String,
          (c['en'] as num).toDouble(),
          (c['ex'] as num).toDouble(),
          (c['qty'] as num).toDouble(),
          (c['fee'] as num).toDouble(),
          risk: (c['risk'] as num?)?.toDouble(),
        );
        expectGolden([r.pnl, r.r], c['out']);
      });
    }
  }, skip: ported ? false : 'tradeResult not ported yet');

  group('journalStats (golden/stats.json)', () {
    final cases =
        (golden['journal_stats'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i];
      test('#$i ${(c['trades'] as List<dynamic>).length} trades', () {
        final trades = [
          for (final t
              in (c['trades'] as List<dynamic>).cast<Map<String, dynamic>>())
            Trade(
              pnl: (t['pnl'] as num).toDouble(),
              r: (t['r'] as num?)?.toDouble(),
            )
        ];
        final s = journalStats(trades);
        if (c['out'] == null) {
          expect(s, isNull);
          return;
        }
        expect(s, isNotNull);
        expectGolden({
          'n': s!.n,
          'wins': s.wins,
          'losses': s.losses,
          'wr': s.wr,
          'net': s.net,
          'pf': s.pf,
          'avg_win': s.avgWin,
          'avg_loss': s.avgLoss,
          'exp': s.exp,
          'avg_r': s.avgR,
          'best': s.best,
          'worst': s.worst,
          'mdd': s.mdd,
          'eq': s.eq,
          'streak': s.streak,
        }, c['out']);
      });
    }
  }, skip: ported ? false : 'journalStats not ported yet');
}
