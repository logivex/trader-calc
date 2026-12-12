/// The journal's trade model and the checks a new trade passes, as in Python
/// `JournalPage.add`. Pure: no database, no providers, no user-visible text.
library;

import 'package:flutter/foundation.dart';
import 'package:trader_core/trader_core.dart';

/// Python `sym[:12]`: the longest symbol, in code points.
const int journalSymbolMaxLength = 12;

/// Python `note[:80]`: the longest note, in code points.
const int journalNoteMaxLength = 80;

/// Stored when the symbol is left blank.
const String journalNoSymbol = '-';

/// Python `SIDE`. [code] is what is stored and what [tradeResult] reads.
enum TradeSide {
  long('Long'),
  short('Short');

  const TradeSide(this.code);

  final String code;

  static TradeSide? fromCode(String code) {
    for (final side in values) {
      if (side.code == code) return side;
    }
    return null;
  }
}

/// Why a form cannot become a trade. The app translates these; the Python
/// message of each one is quoted here.
enum TradeInputError {
  /// "Invalid number in the form."
  invalidNumber,

  /// "Enter entry, exit and quantity."
  missingFields,

  /// "Prices, quantity and risk must be positive."
  notPositive,
}

class TradeInputException implements Exception {
  const TradeInputException(this.error);

  final TradeInputError error;

  @override
  String toString() => 'TradeInputException(${error.name})';
}

/// A checked trade that is not stored yet: it has no id and no time. A form
/// makes one with [TradeDraft.parse]; an imported file row with
/// [TradeDraft.restored].
@immutable
class TradeDraft {
  const TradeDraft._({
    required this.symbol,
    required this.side,
    required this.entry,
    required this.exit,
    required this.quantity,
    required this.fee,
    required this.risk,
    required this.note,
    required this.pnl,
    required this.r,
  });

  /// A trade logged earlier and read back from a file. Its values, [pnl] and
  /// [r] included, are kept as they are: the reader has checked them.
  const TradeDraft.restored({
    required String symbol,
    required TradeSide side,
    required double entry,
    required double exit,
    required double quantity,
    required double fee,
    required double? risk,
    required String note,
    required double pnl,
    required double? r,
  }) : this._(
          symbol: symbol,
          side: side,
          entry: entry,
          exit: exit,
          quantity: quantity,
          fee: fee,
          risk: risk,
          note: note,
          pnl: pnl,
          r: r,
        );

  /// Reads the form texts in Python's order: numbers, then required fields,
  /// then signs. A blank [fee] is 0 and a blank [risk] is no risk.
  ///
  /// Throws [TradeInputException].
  factory TradeDraft.parse({
    required TradeSide side,
    String symbol = '',
    String entry = '',
    String exit = '',
    String quantity = '',
    String fee = '',
    String risk = '',
    String note = '',
  }) {
    final double? en, ex, qty, feeRead, riskRead;
    try {
      en = parseNumber(entry);
      ex = parseNumber(exit);
      qty = parseNumber(quantity);
      feeRead = parseNumber(fee);
      riskRead = parseNumber(risk);
    } on FormatException {
      throw const TradeInputException(TradeInputError.invalidNumber);
    }
    if (en == null || ex == null || qty == null) {
      throw const TradeInputException(TradeInputError.missingFields);
    }
    // Python `parse(fee) or 0.0`: also turns -0.0 into 0.0.
    final feePct = feeRead == null || feeRead == 0 ? 0.0 : feeRead;
    if (en <= 0 ||
        ex <= 0 ||
        qty <= 0 ||
        feePct < 0 ||
        (riskRead != null && riskRead <= 0)) {
      throw const TradeInputException(TradeInputError.notPositive);
    }
    final result = tradeResult(side.code, en, ex, qty, feePct, risk: riskRead);
    // Not in Python: inputs so large that the result overflows are refused,
    // because SQLite stores NaN as NULL.
    final r = result.r;
    if (!result.pnl.isFinite || (r != null && !r.isFinite)) {
      throw const TradeInputException(TradeInputError.invalidNumber);
    }
    final name = symbol.trim().toUpperCase();
    return TradeDraft._(
      symbol: _clip(
        name.isEmpty ? journalNoSymbol : name,
        journalSymbolMaxLength,
      ),
      side: side,
      entry: en,
      exit: ex,
      quantity: qty,
      fee: feePct,
      risk: riskRead,
      note: _clip(note.trim(), journalNoteMaxLength),
      pnl: result.pnl,
      r: r,
    );
  }

  final String symbol;
  final TradeSide side;
  final double entry;
  final double exit;
  final double quantity;

  /// Fee in percent per side.
  final double fee;

  /// Money risked, `null` when not given.
  final double? risk;
  final String note;
  final double pnl;
  final double? r;
}

/// A draft together with the time it was first logged ([JournalTrade.ts]).
typedef DatedDraft = ({TradeDraft draft, String ts});

/// A stored trade. It is a core [Trade], so `journalStats` takes a list of
/// these as it is.
@immutable
class JournalTrade extends Trade {
  const JournalTrade({
    required this.id,
    required this.ts,
    required this.symbol,
    required this.side,
    required this.entry,
    required this.exit,
    required this.quantity,
    required this.fee,
    required this.risk,
    required this.note,
    required super.pnl,
    super.r,
  });

  JournalTrade.fromDraft(
    TradeDraft draft, {
    required this.id,
    required this.ts,
  })  : symbol = draft.symbol,
        side = draft.side,
        entry = draft.entry,
        exit = draft.exit,
        quantity = draft.quantity,
        fee = draft.fee,
        risk = draft.risk,
        note = draft.note,
        super(pnl: draft.pnl, r: draft.r);

  /// Grows with every new trade, so sorting by it gives the logging order.
  final int id;

  /// Local time of logging, `yyyy-MM-dd HH:mm` ([journalTimestamp]).
  final String ts;
  final String symbol;
  final TradeSide side;
  final double entry;
  final double exit;
  final double quantity;
  final double fee;
  final double? risk;
  final String note;

  List<Object?> get _fields => [
        id,
        ts,
        symbol,
        side,
        entry,
        exit,
        quantity,
        fee,
        risk,
        note,
        pnl,
        r,
      ];

  @override
  bool operator ==(Object other) =>
      other is JournalTrade && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);

  @override
  String toString() => 'JournalTrade(${_fields.join(', ')})';
}

/// Python `time.strftime("%Y-%m-%d %H:%M")`.
String journalTimestamp(DateTime time) {
  String pad(int value, [int width = 2]) =>
      value.toString().padLeft(width, '0');
  return '${pad(time.year, 4)}-${pad(time.month)}-${pad(time.day)} '
      '${pad(time.hour)}:${pad(time.minute)}';
}

String _clip(String text, int max) =>
    String.fromCharCodes(text.runes.take(max));
