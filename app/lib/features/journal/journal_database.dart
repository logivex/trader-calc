/// The drift schema of the journal. `journal_database.g.dart` is generated:
/// `dart run build_runner build --delete-conflicting-outputs`, then commit it.
library;

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'journal_database.g.dart';

/// One row per trade; the column names are the keys of Python's
/// `journal.json`.
@DataClassName('JournalRow')
class JournalTrades extends Table {
  /// AUTOINCREMENT: an id is never used twice, so undo cannot collide.
  IntColumn get id => integer().autoIncrement()();
  TextColumn get ts => text()();
  TextColumn get sym => text()();
  TextColumn get side => text()();
  RealColumn get entry => real()();
  RealColumn get exit => real()();
  RealColumn get qty => real()();
  RealColumn get fee => real()();
  RealColumn get risk => real().nullable()();
  TextColumn get note => text()();
  RealColumn get pnl => real()();
  RealColumn get r => real().nullable()();
}

@DriftDatabase(tables: [JournalTrades])
class JournalDatabase extends _$JournalDatabase {
  JournalDatabase(super.e);

  /// `trader_journal.sqlite` in the application support folder. The file is
  /// opened by the first query, not here.
  JournalDatabase.onDevice()
      : super(
          driftDatabase(
            name: 'trader_journal',
            native: const DriftNativeOptions(
              databaseDirectory: getApplicationSupportDirectory,
            ),
          ),
        );

  @override
  int get schemaVersion => 1;
}
