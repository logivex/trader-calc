import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/features/journal/journal_csv.dart';
import 'package:trader_calc_app/features/journal/journal_dates.dart';
import 'package:trader_calc_app/features/journal/journal_repository.dart';
import 'package:trader_calc_app/features/journal/journal_trade.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';

typedef _Day = ({int year, int month, int day});

/// Jalali years with a 30th day in Esfand: the 33-year rule, which is the
/// official calendar for every year the sweep below covers (1399, 1403 and
/// 1408 are the leap years around today).
bool _leap(int year) => (25 * year + 11) % 33 < 8;

int _monthLength(int year, int month) => month <= 6
    ? 31
    : month <= 11
        ? 30
        : (_leap(year) ? 30 : 29);

ProviderContainer _container(Map<String, String> stored) {
  final c = ProviderContainer(
    overrides: [
      keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore(stored)),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('jalaliDay', () {
    // Day counts from 1 Farvardin 1404 = 21 March 2025 with the leap rule above
    // (throwaway Python script), plus two well-known anchors.
    const pinned = <(int, int, int, int, int, int)>[
      (2026, 12, 13, 1405, 9, 22),
      (2026, 1, 1, 1404, 10, 11),
      (2025, 12, 31, 1404, 10, 10),
      (2026, 12, 31, 1405, 10, 10),
      (2027, 3, 20, 1405, 12, 29),
      (2027, 3, 21, 1406, 1, 1),
      (2026, 3, 20, 1404, 12, 29),
      (2026, 3, 21, 1405, 1, 1),
      (2026, 6, 21, 1405, 3, 31),
      (2026, 6, 22, 1405, 4, 1),
      (2026, 7, 23, 1405, 5, 1),
      (2026, 9, 22, 1405, 6, 31),
      (2026, 9, 23, 1405, 7, 1),
      (2026, 10, 22, 1405, 7, 30),
      (2026, 10, 23, 1405, 8, 1),
      (2026, 2, 4, 1404, 11, 15),
      // Leap year 1403: Esfand has 30 days.
      (2025, 3, 20, 1403, 12, 30),
      (2025, 3, 21, 1404, 1, 1),
      (2024, 3, 20, 1403, 1, 1),
      (2024, 2, 29, 1402, 12, 10),
      (2020, 3, 20, 1399, 1, 1),
      (2021, 3, 21, 1400, 1, 1),
      (2023, 3, 21, 1402, 1, 1),
      // Unix epoch and the turn of the millennium.
      (1970, 1, 1, 1348, 10, 11),
      (2000, 1, 1, 1378, 10, 11),
    ];

    test('converts the pinned days', () {
      for (final (gy, gm, gd, jy, jm, jd) in pinned) {
        expect(
          jalaliDay(gy, gm, gd),
          (year: jy, month: jm, day: jd),
          reason: '$gy-$gm-$gd',
        );
      }
    });

    test('every day from 1399 to 1406 follows the one before', () {
      var date = DateTime.utc(2020, 3, 20);
      final last = DateTime.utc(2028, 3, 19);
      _Day prev = jalaliDay(date.year, date.month, date.day)!;
      expect(prev, (year: 1399, month: 1, day: 1));
      while (date.isBefore(last)) {
        date = date.add(const Duration(days: 1));
        final cur = jalaliDay(date.year, date.month, date.day)!;
        final _Day expected;
        if (prev.day < _monthLength(prev.year, prev.month)) {
          expected = (year: prev.year, month: prev.month, day: prev.day + 1);
        } else if (prev.month < 12) {
          expected = (year: prev.year, month: prev.month + 1, day: 1);
        } else {
          expected = (year: prev.year + 1, month: 1, day: 1);
        }
        expect(cur, expected, reason: '$date');
        prev = cur;
      }
    });

    test('a day that does not exist has no Jalali day', () {
      expect(jalaliDay(2026, 2, 30), isNull);
      expect(jalaliDay(2025, 2, 29), isNull);
      expect(jalaliDay(2026, 13, 1), isNull);
      expect(jalaliDay(2026, 0, 1), isNull);
      expect(jalaliDay(2026, 4, 31), isNull);
      expect(jalaliDay(2024, 2, 29), isNotNull);
    });
  });

  group('journalDateText', () {
    test('Gregorian is the stored text, or Python ts[5:10]', () {
      expect(
        journalDateText('2026-12-13 02:41', jalali: false),
        '2026-12-13 02:41',
      );
      expect(
        journalDateText('2026-12-13 02:41', jalali: false, short: true),
        '12-13',
      );
    });

    test('Jalali shows the Jalali day and the same time of day', () {
      expect(
        journalDateText('2026-12-13 02:41', jalali: true),
        '1405/09/22 02:41',
      );
      expect(
        journalDateText('2026-12-13 02:41', jalali: true, short: true),
        '09/22',
      );
      expect(
        journalDateText('2026-03-21 00:05', jalali: true),
        '1405/01/01 00:05',
      );
      expect(
        journalDateText('2025-03-20 23:59', jalali: true),
        '1403/12/30 23:59',
      );
    });

    test('text that is not a stored timestamp is returned as it is', () {
      for (final text in [
        '',
        'abc',
        '2026-12-13',
        '2026-12-13 2:41',
        '2026-12-13T02:41',
        ' 2026-12-13 02:41',
        '2026-02-30 10:00',
        '2026-13-01 10:00',
      ]) {
        expect(journalDateText(text, jalali: true), text, reason: '"$text"');
        expect(journalDateText(text, jalali: false), text, reason: '"$text"');
      }
    });

    test('never throws, also for the ends of the year range', () {
      for (final text in [
        '0001-01-01 00:00',
        '0000-01-01 00:00',
        '9999-12-31 23:59',
      ]) {
        late String shown;
        expect(
          () => shown = journalDateText(text, jalali: true),
          returnsNormally,
          reason: text,
        );
        expect(shown, isNotEmpty);
      }
    });
  });

  group('journalDateTextProvider', () {
    const ts = '2026-12-13 02:41';

    test('English: Gregorian, Western digits', () {
      final c = _container({});
      expect(c.read(journalDateTextProvider)(ts), ts);
      expect(c.read(journalDateTextProvider)(ts, short: true), '12-13');
    });

    test('Persian: Jalali; digits follow their own setting', () {
      final c = _container({'language': 'fa'});
      expect(c.read(journalDateTextProvider)(ts), '1405/09/22 02:41');
      expect(c.read(journalDateTextProvider)(ts, short: true), '09/22');

      final d = _container({'language': 'fa', 'persian_digits': 'true'});
      expect(d.read(journalDateTextProvider)(ts), '۱۴۰۵/۰۹/۲۲ ۰۲:۴۱');
      expect(d.read(journalDateTextProvider)(ts, short: true), '۰۹/۲۲');
    });

    test('English with Persian digits stays Gregorian', () {
      final c = _container({'persian_digits': 'true'});
      expect(c.read(journalDateTextProvider)(ts), '۲۰۲۶-۱۲-۱۳ ۰۲:۴۱');
    });

    test('a change of setting reaches the next read', () {
      final c = _container({});
      final settings = c.read(settingsProvider.notifier);
      expect(c.read(journalDateTextProvider)(ts), ts);
      settings.setLanguage(AppLanguage.fa);
      expect(c.read(journalDateTextProvider)(ts), '1405/09/22 02:41');
      settings.setPersianDigits(true);
      expect(c.read(journalDateTextProvider)(ts), '۱۴۰۵/۰۹/۲۲ ۰۲:۴۱');
      settings.setLanguage(AppLanguage.en);
      expect(c.read(journalDateTextProvider)(ts), '۲۰۲۶-۱۲-۱۳ ۰۲:۴۱');
    });
  });

  group('stored and exported dates stay Gregorian', () {
    test('a new trade is stamped with the Gregorian time', () async {
      final repository = InMemoryJournalRepository(
        clock: () => DateTime(2026, 12, 13, 2, 41),
      );
      final trade = await repository.add(
        TradeDraft.parse(
          side: TradeSide.long,
          entry: '100',
          exit: '110',
          quantity: '1',
        ),
      );
      expect(trade.ts, '2026-12-13 02:41');
      expect(
          journalTimestamp(DateTime(2026, 12, 13, 2, 41)), '2026-12-13 02:41');
    });

    test('showing a date changes neither the trade nor its CSV row', () async {
      final c = _container({'language': 'fa', 'persian_digits': 'true'});
      final repository = InMemoryJournalRepository(
        clock: () => DateTime(2026, 12, 13, 2, 41),
      );
      final trade = await repository.add(
        TradeDraft.parse(
          side: TradeSide.short,
          symbol: 'btc',
          entry: '100',
          exit: '90',
          quantity: '2',
        ),
      );
      final shown = c.read(journalDateTextProvider)(trade.ts);
      expect(shown, isNot(trade.ts));
      expect((await repository.load()).single.ts, '2026-12-13 02:41');

      final csv = encodeJournalCsv(await repository.load());
      expect(csv.split('\r\n')[1], startsWith('2026-12-13 02:41,BTC,Short,'));
      expect(csv, isNot(contains('1405')));
      expect(csv, isNot(contains('۱۴۰۵')));

      // What the file holds reads back as the same Gregorian time.
      final back = decodeJournalCsv(utf8.encode(csv));
      expect(back.trades.single.ts, '2026-12-13 02:41');
    });
  });
}
