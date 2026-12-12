/// The journal as CSV, in the format of Python `JournalPage.export`: the same
/// columns, order, number texts, quoting and CRLF line ends, UTF-8 without a
/// byte order mark. Pure: no files, no widgets, no user-visible words (the app
/// translates [CsvFileError] and [CsvRowError]).
library;

import 'dart:convert';

import 'journal_trade.dart';

/// Python `cols`: the header line of the file.
const List<String> journalCsvColumns = [
  'ts',
  'sym',
  'side',
  'entry',
  'exit',
  'qty',
  'fee',
  'risk',
  'pnl',
  'r',
  'note',
];

/// The file name offered when exporting (Python `initialfile`).
const String journalCsvFileName = 'trader_journal.csv';

/// Why a file as a whole cannot be imported.
enum CsvFileError {
  /// The bytes are not UTF-8 text.
  notUtf8,

  /// The first line is not [journalCsvColumns].
  header,

  /// There is no line under the header.
  noRows,
}

/// Why one row is rejected.
enum CsvRowError {
  /// A quoted field has text after its closing quote.
  quoting,

  /// A quoted field is never closed, so it swallows the rest of the file.
  unclosed,

  /// Not one field per column.
  columnCount,

  /// `ts` is not a real time written `yyyy-MM-dd HH:mm`.
  date,

  /// `side` is neither `Long` nor `Short`.
  side,

  /// Not a finite number, or blank where one is needed.
  number,

  /// Zero or less where only a positive number makes sense.
  notPositive,

  /// A negative fee.
  negative,

  /// Longer than the journal stores.
  tooLong,
}

class JournalCsvException implements Exception {
  const JournalCsvException(this.error);

  final CsvFileError error;

  @override
  String toString() => 'JournalCsvException(${error.name})';
}

/// A rejected row: the line of the file it starts on (the header is line 1),
/// the reason, and the column at fault when there is one.
class CsvProblem {
  const CsvProblem(this.line, this.error, [this.column]);

  final int line;
  final CsvRowError error;
  final String? column;

  @override
  String toString() => 'CsvProblem($line, ${error.name}, $column)';
}

/// What a file holds: the rows that can be stored and the ones that cannot.
class JournalCsvContent {
  const JournalCsvContent(this.trades, this.problems);

  final List<DatedDraft> trades;
  final List<CsvProblem> problems;
}

/// The file of [trades], in the order given.
String encodeJournalCsv(List<JournalTrade> trades) {
  final out = StringBuffer();
  void line(List<String> fields) =>
      out.write('${fields.map(_quoted).join(',')}\r\n');

  line(journalCsvColumns);
  for (final t in trades) {
    line([
      t.ts,
      t.symbol,
      t.side.code,
      csvNumber(t.entry),
      csvNumber(t.exit),
      csvNumber(t.quantity),
      csvNumber(t.fee),
      t.risk == null ? '' : csvNumber(t.risk!),
      csvNumber(t.pnl),
      t.r == null ? '' : csvNumber(t.r!),
      t.note,
    ]);
  }
  return out.toString();
}

/// Python `repr(float)`, which its `csv` writer uses: the shortest digits that
/// read back as the same double, `100.0` for a whole number, and an exponent
/// of two digits or more below 1e-4 and from 1e16 on.
String csvNumber(double value) {
  if (value.isNaN) return 'nan';
  if (value.isInfinite) return value < 0 ? '-inf' : 'inf';
  final sign = value.isNegative ? '-' : '';
  if (value == 0) return '${sign}0.0';

  // Dart's text has the same shortest digits, laid out differently.
  final text = value.abs().toString();
  final e = text.indexOf('e');
  final mantissa = e < 0 ? text : text.substring(0, e);
  final dot = mantissa.indexOf('.');
  var digits = mantissa.replaceFirst('.', '');
  // How many of the digits stand before the decimal point.
  var point = (dot < 0 ? mantissa.length : dot) +
      (e < 0 ? 0 : int.parse(text.substring(e + 1)));
  final zeros = digits.length - digits.replaceFirst(RegExp('^0+'), '').length;
  digits = digits.substring(zeros).replaceFirst(RegExp(r'0+$'), '');
  point -= zeros;

  final exponent = point - 1;
  if (exponent < -4 || exponent >= 16) {
    final rest = digits.length == 1 ? '' : '.${digits.substring(1)}';
    final size = exponent.abs().toString().padLeft(2, '0');
    return '$sign${digits[0]}${rest}e${exponent < 0 ? '-' : '+'}$size';
  }
  if (point <= 0) return '${sign}0.${'0' * -point}$digits';
  if (point >= digits.length) {
    return '$sign$digits${'0' * (point - digits.length)}.0';
  }
  return '$sign${digits.substring(0, point)}.${digits.substring(point)}';
}

/// Python `csv.QUOTE_MINIMAL`.
String _quoted(String field) => field.contains(RegExp('[,"\r\n]'))
    ? '"${field.replaceAll('"', '""')}"'
    : field;

/// Reads a file written by [encodeJournalCsv] or by the Python app. A byte
/// order mark and LF line ends, as spreadsheet programs write them, are
/// accepted; empty lines are passed over.
///
/// Throws [JournalCsvException] when nothing in the file can be trusted.
JournalCsvContent decodeJournalCsv(List<int> bytes) {
  final String text;
  try {
    // The decoder drops a leading byte order mark.
    text = utf8.decode(bytes);
  } on FormatException {
    throw const JournalCsvException(CsvFileError.notUtf8);
  }

  final records = _records(text);
  if (records.isEmpty || !_isHeader(records.first)) {
    throw const JournalCsvException(CsvFileError.header);
  }
  final rows = [
    for (final record in records.skip(1))
      if (record.broken ||
          record.unclosed ||
          record.fields.any((f) => f.isNotEmpty))
        record,
  ];
  if (rows.isEmpty) throw const JournalCsvException(CsvFileError.noRows);

  final trades = <DatedDraft>[];
  final problems = <CsvProblem>[];
  for (final row in rows) {
    try {
      trades.add(_trade(row));
    } on _Rejected catch (bad) {
      problems.add(CsvProblem(row.line, bad.error, bad.column));
    }
  }
  return JournalCsvContent(trades, problems);
}

bool _isHeader(_Record record) =>
    !record.broken &&
    !record.unclosed &&
    record.fields.length == journalCsvColumns.length &&
    record.fields.join(',') == journalCsvColumns.join(',');

class _Record {
  const _Record(
    this.line,
    this.fields, {
    required this.broken,
    this.unclosed = false,
  });

  final int line;
  final List<String> fields;
  final bool broken;
  final bool unclosed;
}

/// Splits CSV text into records. A quoted field may hold commas, quotes and
/// line breaks; a quote inside an unquoted field is an ordinary character.
List<_Record> _records(String text) {
  final records = <_Record>[];
  var fields = <String>[];
  final field = StringBuffer();
  var line = 1;
  var start = 1;
  var quoted = false; // inside quotes
  var closed = false; // after the closing quote of this field
  var broken = false;

  void endField() {
    fields.add(field.toString());
    field.clear();
    closed = false;
  }

  void endRecord() {
    endField();
    // Still inside quotes only when the text ran out.
    records.add(_Record(start, fields, broken: broken, unclosed: quoted));
    fields = <String>[];
    broken = false;
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    final crlf = c == '\r' && i + 1 < text.length && text[i + 1] == '\n';
    // A line ends at LF, at CRLF (counted on its LF) or at a lone CR.
    if (c == '\n' || (c == '\r' && !crlf)) line++;

    if (quoted) {
      if (c != '"') {
        field.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
        closed = true;
      }
    } else if (c == ',') {
      endField();
    } else if (c == '\r' || c == '\n') {
      if (crlf) {
        i++;
        line++;
      }
      endRecord();
      start = line;
    } else if (c == '"' && field.isEmpty && !closed) {
      quoted = true;
    } else {
      if (closed) broken = true;
      field.write(c);
    }
  }

  // The last line may have no line end.
  if (quoted || closed || field.isNotEmpty || fields.isNotEmpty) endRecord();
  return records;
}

class _Rejected implements Exception {
  const _Rejected(this.error, [this.column]);

  final CsvRowError error;
  final String? column;
}

DatedDraft _trade(_Record record) {
  if (record.unclosed) throw const _Rejected(CsvRowError.unclosed);
  if (record.broken) throw const _Rejected(CsvRowError.quoting);
  if (record.fields.length != journalCsvColumns.length) {
    throw const _Rejected(CsvRowError.columnCount);
  }
  final row = {
    for (var i = 0; i < journalCsvColumns.length; i++)
      journalCsvColumns[i]: record.fields[i],
  };

  double number(String column) {
    final value = double.tryParse(row[column]!);
    if (value == null || !value.isFinite) {
      throw _Rejected(CsvRowError.number, column);
    }
    return value;
  }

  double positive(String column) {
    final value = number(column);
    if (value <= 0) throw _Rejected(CsvRowError.notPositive, column);
    return value;
  }

  String text(String column, int max) {
    final value = row[column]!;
    if (value.runes.length > max) throw _Rejected(CsvRowError.tooLong, column);
    return value;
  }

  final ts = row['ts']!;
  if (!_isTimestamp(ts)) throw const _Rejected(CsvRowError.date, 'ts');
  final symbol = text('sym', journalSymbolMaxLength);
  final side = TradeSide.fromCode(row['side']!);
  if (side == null) throw const _Rejected(CsvRowError.side, 'side');
  final entry = positive('entry');
  final exit = positive('exit');
  final quantity = positive('qty');
  // A blank fee is no fee, as in the form.
  final fee = row['fee']!.isEmpty ? 0.0 : number('fee');
  if (fee < 0) throw const _Rejected(CsvRowError.negative, 'fee');
  final risk = row['risk']!.isEmpty ? null : positive('risk');
  final pnl = number('pnl');
  final r = row['r']!.isEmpty ? null : number('r');

  return (
    ts: ts,
    draft: TradeDraft.restored(
      symbol: symbol.isEmpty ? journalNoSymbol : symbol,
      side: side,
      entry: entry,
      exit: exit,
      quantity: quantity,
      fee: fee == 0 ? 0.0 : fee,
      risk: risk,
      note: text('note', journalNoteMaxLength),
      pnl: pnl,
      r: r,
    ),
  );
}

/// Whether [text] is what [journalTimestamp] writes for a real time.
bool _isTimestamp(String text) {
  final match =
      RegExp(r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$').firstMatch(text);
  if (match == null) return false;
  final parts = [for (var i = 1; i <= 5; i++) int.parse(match.group(i)!)];
  // UTC has no skipped hours; a day or month that does not exist rolls over
  // and then reads differently.
  final time = DateTime.utc(parts[0], parts[1], parts[2], parts[3], parts[4]);
  return journalTimestamp(time) == text;
}
