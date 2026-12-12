import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/features/journal/journal_trade.dart';

TradeDraft _draft({
  TradeSide side = TradeSide.long,
  String symbol = 'btc',
  String entry = '100',
  String exit = '110',
  String quantity = '2',
  String fee = '',
  String risk = '',
  String note = '',
}) =>
    TradeDraft.parse(
      side: side,
      symbol: symbol,
      entry: entry,
      exit: exit,
      quantity: quantity,
      fee: fee,
      risk: risk,
      note: note,
    );

Matcher _fails(TradeInputError error) => throwsA(
      isA<TradeInputException>().having((e) => e.error, 'error', error),
    );

void main() {
  test('result of a long and a short trade', () {
    final long = _draft(fee: '0.1', risk: '10');
    expect(long.pnl, closeTo(19.58, 1e-9));
    expect(long.r, closeTo(1.958, 1e-9));
    expect(long.fee, 0.1);
    expect(long.risk, 10);

    final short = _draft(side: TradeSide.short);
    expect(short.pnl, -20);
    expect(short.fee, 0);
    expect(short.risk, isNull);
    expect(short.r, isNull);
  });

  test('symbol and note are trimmed, defaulted and cut as in Python', () {
    expect(_draft(symbol: '  eth ').symbol, 'ETH');
    expect(_draft(symbol: '   ').symbol, journalNoSymbol);
    expect(_draft(symbol: 'abcdefghijklmnop').symbol, 'ABCDEFGHIJKL');
    expect(_draft(note: '  ${'x' * 90} ').note, 'x' * 80);
    // The limit counts code points, so no surrogate pair is split.
    expect(_draft(note: '😀' * 90).note, '😀' * 80);
  });

  test('numbers are read like every other field', () {
    final draft = _draft(entry: '۱۰۰', exit: '1.1k', quantity: '1,000');
    expect(draft.entry, 100);
    expect(draft.exit, 1100);
    expect(draft.quantity, 1000);
  });

  test('refuses what Python refuses, in Python order', () {
    expect(
      () => _draft(entry: '', risk: 'abc'),
      _fails(TradeInputError.invalidNumber),
    );
    for (final blank in [
      () => _draft(entry: ''),
      () => _draft(exit: ''),
      () => _draft(quantity: ''),
    ]) {
      expect(blank, _fails(TradeInputError.missingFields));
    }
    for (final bad in [
      () => _draft(entry: '0'),
      () => _draft(exit: '-1'),
      () => _draft(quantity: '0'),
      () => _draft(fee: '-0.1'),
      () => _draft(risk: '0'),
      () => _draft(risk: '-5'),
    ]) {
      expect(bad, _fails(TradeInputError.notPositive));
    }
  });

  test('refuses a result that overflows', () {
    expect(
      () => _draft(entry: '1e308', exit: '1e308', quantity: '1e10'),
      _fails(TradeInputError.invalidNumber),
    );
  });

  test('time stamp has Python format', () {
    expect(journalTimestamp(DateTime(2026, 3, 5, 7, 9)), '2026-03-05 07:09');
  });
}
