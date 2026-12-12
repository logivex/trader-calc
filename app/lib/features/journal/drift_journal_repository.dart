/// [JournalRepository] on a SQLite file through drift.
library;

import 'package:drift/drift.dart';

import 'journal_database.dart';
import 'journal_repository.dart';
import 'journal_trade.dart';

class DriftJournalRepository extends UndoableJournalRepository {
  /// Takes over [database]: [close] closes it.
  DriftJournalRepository(this._db, {super.clock});

  final JournalDatabase _db;

  @override
  Future<List<JournalTrade>> load() async {
    final query = _db.select(_db.journalTrades)
      ..orderBy([(t) => OrderingTerm.asc(t.id)]);
    return _trades(await query.get());
  }

  @override
  Future<JournalTrade> insert(TradeDraft draft, String ts) async {
    final trade = JournalTrade.fromDraft(draft, id: 0, ts: ts);
    final row = await _db
        .into(_db.journalTrades)
        .insertReturning(_companion(trade, const Value.absent()));
    return _trade(row)!;
  }

  @override
  Future<int> addAll(List<DatedDraft> drafts) =>
      _db.transaction(() => super.addAll(drafts));

  @override
  Future<void> restore(JournalTrade trade) async {
    await _db
        .into(_db.journalTrades)
        .insert(_companion(trade, Value(trade.id)));
  }

  @override
  Future<JournalTrade?> remove(int id) => _db.transaction(() async {
        final query = _db.select(_db.journalTrades)
          ..where((t) => t.id.equals(id));
        final row = await query.getSingleOrNull();
        if (row == null) return null;
        await (_db.delete(_db.journalTrades)..where((t) => t.id.equals(id)))
            .go();
        return _trade(row);
      });

  @override
  Future<List<JournalTrade>> removeAll() => _db.transaction(() async {
        final trades = await load();
        await _db.delete(_db.journalTrades).go();
        return trades;
      });

  @override
  Future<void> close() => _db.close();

  List<JournalTrade> _trades(List<JournalRow> rows) => [
        for (final row in rows)
          if (_trade(row) case final trade?) trade,
      ];

  /// `null` for a row that cannot be read: it is skipped, as Python skips a
  /// damaged entry.
  JournalTrade? _trade(JournalRow row) {
    final side = TradeSide.fromCode(row.side);
    if (side == null) return null;
    return JournalTrade(
      id: row.id,
      ts: row.ts,
      symbol: row.sym,
      side: side,
      entry: row.entry,
      exit: row.exit,
      quantity: row.qty,
      fee: row.fee,
      risk: row.risk,
      note: row.note,
      pnl: row.pnl,
      r: row.r,
    );
  }

  JournalTradesCompanion _companion(JournalTrade trade, Value<int> id) =>
      JournalTradesCompanion.insert(
        id: id,
        ts: trade.ts,
        sym: trade.symbol,
        side: trade.side.code,
        entry: trade.entry,
        exit: trade.exit,
        qty: trade.quantity,
        fee: trade.fee,
        risk: Value(trade.risk),
        note: trade.note,
        pnl: trade.pnl,
        r: Value(trade.r),
      );
}
