import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/features/journal/drift_journal_repository.dart';
import 'package:trader_calc_app/features/journal/journal_database.dart';
import 'package:trader_calc_app/features/journal/journal_repository.dart';
import 'package:trader_calc_app/features/journal/journal_trade.dart';
import 'package:trader_core/trader_core.dart';

DateTime _clock() => DateTime(2026, 12, 13, 9, 5);

TradeDraft _draft(String symbol, {String exit = '110', String risk = ''}) =>
    TradeDraft.parse(
      side: TradeSide.long,
      symbol: symbol,
      entry: '100',
      exit: exit,
      quantity: '1',
      risk: risk,
    );

Future<List<String>> _symbols(JournalRepository repository) async =>
    [for (final trade in await repository.load()) trade.symbol];

void _contract(String name, JournalRepository Function() create) {
  group(name, () {
    late JournalRepository repository;
    setUp(() => repository = create());
    tearDown(() => repository.close());

    test('add stores every field, oldest first', () async {
      expect(await repository.load(), isEmpty);
      final first = await repository.add(_draft('a', risk: '5'));
      final second = await repository.add(_draft('b', exit: '90'));
      expect(await repository.load(), [first, second]);
      expect(first.ts, '2026-12-13 09:05');
      expect(first.pnl, 10);
      expect(first.r, 2);
      expect(second.risk, isNull);
      expect(second.r, isNull);
      expect(second.id, greaterThan(first.id));
      expect(journalStats(await repository.load())!.net, 0);
    });

    test('undo puts a deleted trade back in its place', () async {
      final a = await repository.add(_draft('a'));
      final b = await repository.add(_draft('b'));
      await repository.add(_draft('c'));
      expect(await repository.delete(a.id), isTrue);
      expect(await repository.delete(b.id), isTrue);
      expect(await repository.delete(b.id), isFalse);
      expect(await _symbols(repository), ['C']);
      expect(await repository.undoDelete(), b);
      expect(await repository.undoDelete(), a);
      expect(await repository.undoDelete(), isNull);
      expect(await _symbols(repository), ['A', 'B', 'C']);
    });

    test('the id of a deleted trade is not used again', () async {
      final a = await repository.add(_draft('a'));
      await repository.delete(a.id);
      final b = await repository.add(_draft('b'));
      expect(b.id, greaterThan(a.id));
      await repository.undoDelete();
      expect(await _symbols(repository), ['A', 'B']);
    });

    test('addAll appends with new ids and keeps each time', () async {
      final kept = await repository.add(_draft('a'));
      expect(
        await repository.addAll([
          (draft: _draft('b'), ts: '2020-01-02 03:04'),
          (draft: _draft('a'), ts: kept.ts),
        ]),
        2,
      );
      final all = await repository.load();
      expect(all.first, kept);
      expect([for (final t in all) t.symbol], ['A', 'B', 'A']);
      expect(
          [for (final t in all) t.ts], [kept.ts, '2020-01-02 03:04', kept.ts]);
      expect({for (final t in all) t.id}, hasLength(3));
    });

    test('clear all is undone one trade at a time, oldest first', () async {
      expect(await repository.clearAll(), 0);
      await repository.add(_draft('a'));
      await repository.add(_draft('b'));
      expect(await repository.clearAll(), 2);
      expect(await repository.load(), isEmpty);
      await repository.undoDelete();
      expect(await _symbols(repository), ['A']);
      await repository.undoDelete();
      expect(await _symbols(repository), ['A', 'B']);
    });
  });
}

void main() {
  _contract('in memory', () => InMemoryJournalRepository(clock: _clock));
  _contract(
    'drift',
    () => DriftJournalRepository(
      JournalDatabase(NativeDatabase.memory()),
      clock: _clock,
    ),
  );

  test('drift keeps trades, but not the undo list, across a restart', () async {
    final folder = Directory.systemTemp.createTempSync('journal_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/journal.sqlite');
    DriftJournalRepository open() => DriftJournalRepository(
          JournalDatabase(NativeDatabase(file)),
          clock: _clock,
        );

    var repository = open();
    final kept = await repository.add(_draft('a', risk: '4'));
    final gone = await repository.add(_draft('b'));
    await repository.delete(gone.id);
    await repository.close();

    repository = open();
    addTearDown(() => repository.close());
    expect(await repository.load(), [kept]);
    expect(await repository.undoDelete(), isNull);
  });
}
