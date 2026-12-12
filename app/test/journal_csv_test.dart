import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/features/journal/journal_csv.dart';
import 'package:trader_calc_app/features/journal/journal_repository.dart';
import 'package:trader_calc_app/features/journal/journal_trade.dart';

const _header = 'ts,sym,side,entry,exit,qty,fee,risk,pnl,r,note';
const _good = '2026-01-02 03:04,BTC,Long,1,2,3,0,,3.0,,';

JournalTrade _trade(int id, {String symbol = 'BTC', String note = ''}) =>
    JournalTrade(
      id: id,
      ts: '2026-12-13 09:05',
      symbol: symbol,
      side: TradeSide.short,
      entry: 100,
      exit: 0.00001,
      quantity: 1e16,
      fee: 0.05,
      risk: null,
      note: note,
      pnl: -12.5,
      r: null,
    );

JournalCsvContent _decode(String text) => decodeJournalCsv(utf8.encode(text));

Matcher _fileError(CsvFileError error) => throwsA(
      isA<JournalCsvException>().having((e) => e.error, 'error', error),
    );

void main() {
  test('writes what Python csv.writer writes', () {
    expect(
      encodeJournalCsv([_trade(1, note: 'a,b "c"')]),
      '$_header\r\n'
      '2026-12-13 09:05,BTC,Short,100.0,1e-05,1e+16,0.05,,-12.5,,'
      '"a,b ""c"""\r\n',
    );
  });

  test('numbers are written as Python repr', () {
    final expected = <double, String>{
      0: '0.0',
      1: '1.0',
      -2.5: '-2.5',
      0.0001: '0.0001',
      0.00001: '1e-05',
      1.5e-7: '1.5e-07',
      123456.789: '123456.789',
      9999999999999998: '9999999999999998.0',
      1e16: '1e+16',
      1.5e300: '1.5e+300',
    };
    expected.forEach((value, text) => expect(csvNumber(value), text));
    expect(csvNumber(-0.0), '-0.0');
  });

  test('round trip keeps commas, quotes, line breaks and Persian', () async {
    final trades = [
      _trade(1, symbol: 'A,B', note: 'خرید در حمایت، «تأیید»'),
      _trade(2, symbol: 'طلا', note: 'say "hi", twice'),
      _trade(3, symbol: 'A"B', note: 'two\r\nlines\nand, a "quote"'),
      _trade(4, symbol: '-', note: '""'),
    ];
    final content = _decode(encodeJournalCsv(trades));
    expect(content.problems, isEmpty);

    final repository = InMemoryJournalRepository();
    await repository.addAll(content.trades);
    expect(await repository.load(), trades);
  });

  test('accepts a byte order mark, LF, CR and empty lines', () {
    final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode('$_header\n$_good\n\n')];
    expect(decodeJournalCsv(bytes).trades, hasLength(1));
    expect(
        _decode('$_header\r$_good\r,,,,,,,,,,\r$_good').trades, hasLength(2));
  });

  test('rejects bad rows one by one and keeps the good ones', () {
    const rows = <String, (CsvRowError, String?)>{
      '2026-02-30 03:04,BTC,Long,1,2,3,0,,3,,': (CsvRowError.date, 'ts'),
      '2026-01-02 03:04,BTC,long,1,2,3,0,,3,,': (CsvRowError.side, 'side'),
      '2026-01-02 03:04,BTC,Long,0,2,3,0,,3,,': (
        CsvRowError.notPositive,
        'entry'
      ),
      '2026-01-02 03:04,BTC,Long,1,NaN,3,0,,3,,': (CsvRowError.number, 'exit'),
      '2026-01-02 03:04,BTC,Long,1,2,,0,,3,,': (CsvRowError.number, 'qty'),
      '2026-01-02 03:04,BTC,Long,1,2,3,-1,,3,,': (CsvRowError.negative, 'fee'),
      '2026-01-02 03:04,BTC,Long,1,2,3,0,0,3,,': (
        CsvRowError.notPositive,
        'risk'
      ),
      '2026-01-02 03:04,ABCDEFGHIJKLM,Long,1,2,3,0,,3,,': (
        CsvRowError.tooLong,
        'sym'
      ),
      '2026-01-02 03:04,"A"B,Long,1,2,3,0,,3,,': (CsvRowError.quoting, null),
      'x,y': (CsvRowError.columnCount, null),
    };
    for (final MapEntry(:key, :value) in rows.entries) {
      final content = _decode('$_header\n$_good\n$key\n$_good\n');
      expect(content.trades, hasLength(2), reason: key);
      final problem = content.problems.single;
      expect(problem.line, 3, reason: key);
      expect((problem.error, problem.column), value, reason: key);
    }
  });

  test('an unclosed quote is reported once, at its line', () {
    final open = _decode('$_header\n$_good\n'
        '2026-01-02 03:04,BTC,Long,1,2,3,0,,3,,"open\n$_good\n');
    expect(open.trades, hasLength(1));
    expect(open.problems.single.line, 3);
    expect(open.problems.single.error, CsvRowError.unclosed);
  });

  test('refuses a file that is not the journal format', () {
    expect(() => _decode(''), _fileError(CsvFileError.header));
    expect(() => _decode('a,b\n1,2'), _fileError(CsvFileError.header));
    expect(() => _decode('$_header\r\n'), _fileError(CsvFileError.noRows));
    expect(
      () => decodeJournalCsv([0xff, 0xfe, 0]),
      _fileError(CsvFileError.notUtf8),
    );
  });
}
