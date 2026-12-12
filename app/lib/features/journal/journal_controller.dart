/// The journal screen's state: the stored trades and the one message line.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'journal_form.dart';
import 'journal_providers.dart';
import 'journal_repository.dart';
import 'journal_trade.dart';

/// What the message line says. The screen translates it.
@immutable
sealed class JournalNote {
  const JournalNote();
}

final class TradeRefused extends JournalNote {
  const TradeRefused(this.error);

  final TradeInputError error;
}

final class TradeLogged extends JournalNote {
  const TradeLogged(this.pnl, this.r);

  final double pnl;
  final double? r;
}

final class TradeDeleted extends JournalNote {
  const TradeDeleted();
}

final class StorageFailed extends JournalNote {
  const StorageFailed();
}

@immutable
class JournalState {
  const JournalState({this.trades, this.note});

  /// Oldest first; `null` until the first load answers.
  final List<JournalTrade>? trades;
  final JournalNote? note;
}

class JournalController extends Notifier<JournalState> {
  late JournalRepository _repository;
  bool _adding = false;

  @override
  JournalState build() {
    _repository = ref.watch(journalRepositoryProvider);
    // A microtask: the state cannot change while it is being built.
    unawaited(Future.microtask(_reload));
    return const JournalState();
  }

  void _show(JournalNote note) =>
      state = JournalState(trades: state.trades, note: note);

  Future<void> _reload() async {
    try {
      final trades = await _repository.load();
      state = JournalState(trades: trades, note: state.note);
    } catch (_) {
      _show(const StorageFailed());
    }
  }

  /// Runs one change of the storage and reloads. `false` when it failed.
  Future<bool> _change(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      _show(const StorageFailed());
      return false;
    }
    await _reload();
    return true;
  }

  /// Python `add`. `true` when the trade was stored. A second call while one
  /// is being stored does nothing, so a double press logs one trade.
  Future<bool> add() async {
    if (_adding) return false;
    final form = ref.read(journalFormProvider);
    String text(String key) => form[key] ?? '';
    final TradeDraft draft;
    try {
      draft = TradeDraft.parse(
        side: TradeSide.fromCode(text(JournalField.side)) ?? TradeSide.long,
        symbol: text(JournalField.symbol),
        entry: text(JournalField.entry),
        exit: text(JournalField.exit),
        quantity: text(JournalField.quantity),
        fee: text(JournalField.fee),
        risk: text(JournalField.risk),
        note: text(JournalField.note),
      );
    } on TradeInputException catch (e) {
      _show(TradeRefused(e.error));
      return false;
    }
    _adding = true;
    try {
      return await _change(() async {
        await _repository.add(draft);
        ref.read(journalFormProvider.notifier).clearTrade();
        _show(TradeLogged(draft.pnl, draft.r));
      });
    } finally {
      _adding = false;
    }
  }

  Future<void> delete(int id) => _change(() async {
        if (await _repository.delete(id)) _show(const TradeDeleted());
      });

  /// Silent when there is nothing to undo, as in Python.
  Future<void> undoDelete() => _change(() async {
        await _repository.undoDelete();
      });

  /// The screen asks first.
  Future<void> clearAll() => _change(() async {
        await _repository.clearAll();
      });
}

final journalProvider =
    NotifierProvider<JournalController, JournalState>(JournalController.new);
