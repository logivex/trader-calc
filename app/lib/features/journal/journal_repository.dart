/// Where journal trades live. The screens use [JournalRepository] only, so
/// they never touch SQL.
library;

import 'package:flutter/foundation.dart';

import 'journal_trade.dart';

/// Python `JournalPage`: add, delete, undo and clear all. Every method may
/// throw when the storage fails.
abstract interface class JournalRepository {
  /// All trades, oldest first.
  Future<List<JournalTrade>> load();

  /// Stores [draft] with the next id and the current time.
  Future<JournalTrade> add(TradeDraft draft);

  /// Stores [drafts] after the trades already there, in their order, each
  /// under a new id and with its own time: all of them or, when the storage
  /// fails, none. Stored trades are never changed. Returns how many were added.
  Future<int> addAll(List<DatedDraft> drafts);

  /// Removes one trade and keeps it for [undoDelete]. `false` when no trade
  /// has this [id].
  Future<bool> delete(int id);

  /// Brings back the most recently removed trade, or `null` when there is
  /// none. What can be undone is kept until the app closes.
  Future<JournalTrade?> undoDelete();

  /// Removes every trade and returns how many there were. [undoDelete] then
  /// brings them back one at a time, oldest first. Asking the user first is
  /// the caller's job.
  Future<int> clearAll();

  Future<void> close();
}

/// The undo stack shared by all implementations (Python `self.undo`); a
/// subclass only stores rows.
abstract class UndoableJournalRepository implements JournalRepository {
  UndoableJournalRepository({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final List<JournalTrade> _undo = [];

  /// Stores [draft] under a new id that was never used before.
  @protected
  Future<JournalTrade> insert(TradeDraft draft, String ts);

  /// Stores a removed trade again, under its old id.
  @protected
  Future<void> restore(JournalTrade trade);

  /// Removes and returns the trade, or `null` when there is none.
  @protected
  Future<JournalTrade?> remove(int id);

  /// Removes and returns every trade, oldest first.
  @protected
  Future<List<JournalTrade>> removeAll();

  @override
  Future<JournalTrade> add(TradeDraft draft) =>
      insert(draft, journalTimestamp(_clock()));

  @override
  Future<int> addAll(List<DatedDraft> drafts) async {
    for (final row in drafts) {
      await insert(row.draft, row.ts);
    }
    return drafts.length;
  }

  @override
  Future<bool> delete(int id) async {
    final trade = await remove(id);
    if (trade == null) return false;
    _undo.add(trade);
    return true;
  }

  @override
  Future<JournalTrade?> undoDelete() async {
    if (_undo.isEmpty) return null;
    // Taken off before the write, so a second call cannot restore it twice.
    final trade = _undo.removeLast();
    try {
      await restore(trade);
    } catch (_) {
      _undo.add(trade);
      rethrow;
    }
    return trade;
  }

  @override
  Future<int> clearAll() async {
    final removed = await removeAll();
    _undo.addAll(removed.reversed);
    return removed.length;
  }
}

/// Journal held in memory only: the fake for tests and the provider default.
class InMemoryJournalRepository extends UndoableJournalRepository {
  InMemoryJournalRepository({super.clock});

  final List<JournalTrade> _trades = [];
  int _lastId = 0;

  @override
  Future<List<JournalTrade>> load() async => List.unmodifiable(_trades);

  @override
  Future<JournalTrade> insert(TradeDraft draft, String ts) async {
    final trade = JournalTrade.fromDraft(draft, id: ++_lastId, ts: ts);
    _trades.add(trade);
    return trade;
  }

  @override
  Future<void> restore(JournalTrade trade) async {
    _trades
      ..add(trade)
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  @override
  Future<JournalTrade?> remove(int id) async {
    final index = _trades.indexWhere((trade) => trade.id == id);
    return index < 0 ? null : _trades.removeAt(index);
  }

  @override
  Future<List<JournalTrade>> removeAll() async {
    final all = List<JournalTrade>.of(_trades);
    _trades.clear();
    return all;
  }

  @override
  Future<void> close() async {}
}
