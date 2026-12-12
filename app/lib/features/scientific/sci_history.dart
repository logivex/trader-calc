/// How the scientific calculator saves its history and expression: pure
/// functions, no providers. The Python app keeps `history.json`
/// (`load_history`, `save_history`) and `STORE["inputs"]["Calculator"]`
/// (`CalcPage.snapshot`); here both are JSON text in the key-value store.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Python `history[-200:]`: how many records are kept.
const int sciHistoryLimit = 200;

/// Python `render_history`: how many of the newest records are listed.
const int sciHistoryShown = 100;

/// Key of the saved history in the key-value store.
const String sciHistoryKey = 'history_scientific';

/// One history line: the typed expression, the result as shown (`fmtCalc`)
/// and the result as it is inserted again (`rawCalc`).
@immutable
class SciRecord {
  const SciRecord({required this.expr, required this.res, required this.raw});

  final String expr;
  final String res;
  final String raw;

  @override
  bool operator ==(Object other) =>
      other is SciRecord &&
      other.expr == expr &&
      other.res == res &&
      other.raw == raw;

  @override
  int get hashCode => Object.hash(expr, res, raw);

  @override
  String toString() => 'SciRecord($expr = $res, raw $raw)';
}

/// [items] with [record] added, at most [sciHistoryLimit] long. A record equal
/// to the last one is not added again: then [items] itself is returned.
List<SciRecord> appendSciRecord(List<SciRecord> items, SciRecord record) {
  if (items.isNotEmpty && items.last == record) return items;
  return _newest([...items, record]);
}

List<SciRecord> _newest(List<SciRecord> items) => List.unmodifiable(
      items.length > sciHistoryLimit
          ? items.sublist(items.length - sciHistoryLimit)
          : items,
    );

String encodeSciHistory(List<SciRecord> items) => jsonEncode([
      for (final r in items) {'expr': r.expr, 'res': r.res, 'raw': r.raw},
    ]);

/// Python `load_history`: a missing or damaged value is an empty history, and
/// an entry without the three texts is skipped.
List<SciRecord> decodeSciHistory(String? saved) {
  final data = _decode(saved);
  if (data is! List<dynamic>) return const [];
  final items = <SciRecord>[];
  for (final entry in data) {
    if (entry
        case {
          'expr': final String expr,
          'res': final String res,
          'raw': final String raw,
        }) {
      items.add(SciRecord(expr: expr, res: res, raw: raw));
    }
  }
  return _newest(items);
}

/// Python `CalcPage.snapshot`: only the expression is saved. DEG/RAD, INV,
/// memory and `ans` start fresh every time.
String encodeSciExpression(String text) => jsonEncode({'expr': text});

/// Python `CalcPage.restore`; anything unreadable gives an empty expression.
String decodeSciExpression(String? saved) =>
    switch (_decode(saved)) { {'expr': final String text} => text, _ => '' };

Object? _decode(String? saved) {
  if (saved == null || saved.isEmpty) return null;
  try {
    return jsonDecode(saved);
  } on FormatException {
    return null;
  }
}
