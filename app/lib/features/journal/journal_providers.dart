import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'journal_repository.dart';
import 'journal_trade.dart';

/// The journal storage. In memory by default (tests); `main` overrides it with
/// the drift one.
final journalRepositoryProvider = Provider<JournalRepository>((ref) {
  final repository = InMemoryJournalRepository();
  ref.onDispose(repository.close);
  return repository;
});

/// Every stored trade, oldest first, read from [journalRepositoryProvider].
/// The screen shows the loading state while it waits and a notice when the
/// storage fails. Whoever adds, deletes or clears trades invalidates it.
final journalTradesProvider = FutureProvider.autoDispose<List<JournalTrade>>(
  (ref) => ref.watch(journalRepositoryProvider).load(),
);
