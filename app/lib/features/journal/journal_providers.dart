import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'journal_repository.dart';

/// The journal storage. In memory by default (tests); `main` overrides it with
/// the drift one.
final journalRepositoryProvider = Provider<JournalRepository>((ref) {
  final repository = InMemoryJournalRepository();
  ref.onDispose(repository.close);
  return repository;
});
