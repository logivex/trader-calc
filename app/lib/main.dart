import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'features/journal/drift_journal_repository.dart';
import 'features/journal/journal_database.dart';
import 'features/journal/journal_providers.dart';
import 'features/settings/app_settings.dart';
import 'features/settings/key_value_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SharedPreferencesStore.open();
  runApp(
    ProviderScope(
      overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        journalRepositoryProvider.overrideWith((ref) {
          final repository = DriftJournalRepository(JournalDatabase.onDevice());
          ref.onDispose(repository.close);
          return repository;
        }),
      ],
      child: const TraderCalcApp(),
    ),
  );
}
