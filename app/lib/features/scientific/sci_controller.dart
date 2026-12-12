/// Logic of the scientific calculator: a port of the Python `CalcPage`
/// without its widgets. The screen only shows [SciState] and calls
/// [SciController].
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../calculators/calc_inputs_storage.dart';
import '../settings/app_settings.dart';
import 'sci_history.dart';

/// Id under which the expression is saved ([calcInputsKey]).
const String sciInputsId = 'scientific';

/// The keys that INV changes (Python `FN_NORMAL` and `FN_INV`). Their captions
/// are mathematical notation, the same in every language.
enum SciFunction {
  sin('sin', 'sin(', 'sin⁻¹', 'asin('),
  cos('cos', 'cos(', 'cos⁻¹', 'acos('),
  tan('tan', 'tan(', 'tan⁻¹', 'atan('),
  ln('ln', 'ln(', 'eˣ', 'exp('),
  log('log', 'log(', '10ˣ', '10^(');

  const SciFunction(this._label, this._text, this._invLabel, this._invText);

  final String _label;
  final String _text;
  final String _invLabel;
  final String _invText;

  /// Caption of the key.
  String label({required bool inv}) => inv ? _invLabel : _label;

  /// What pressing the key inserts.
  String insertion({required bool inv}) => inv ? _invText : _text;
}

/// What the line under the expression is.
enum SciResultKind {
  /// Nothing to show.
  none,

  /// Live value of an expression that is not evaluated yet.
  preview,

  /// Result of [SciController.evaluate].
  value,

  /// Why [SciController.evaluate] failed.
  error,
}

@immutable
class SciResult {
  const SciResult._(this.kind, this.text);
  const SciResult.preview(String text) : this._(SciResultKind.preview, text);
  const SciResult.value(String text) : this._(SciResultKind.value, text);
  const SciResult.error(String message) : this._(SciResultKind.error, message);

  static const SciResult none = SciResult._(SciResultKind.none, '');

  final SciResultKind kind;

  /// The formatted number; for [SciResultKind.error] the core's English
  /// `CalcError` message, which the UI shows through `S.calcError`.
  final String text;

  @override
  bool operator ==(Object other) =>
      other is SciResult && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);

  @override
  String toString() => 'SciResult(${kind.name}, $text)';
}

@immutable
class SciState {
  const SciState({
    this.text = '',
    this.cursor = 0,
    this.deg = true,
    this.inv = false,
    this.fresh = false,
    this.ans = 0,
    this.memory = 0,
    this.result = SciResult.none,
    this.lastRaw = '',
    this.history = const [],
    this.historyPos = 0,
  });

  /// The expression, and where the keypad inserts into it.
  final String text;
  final int cursor;

  /// Angles in degrees (otherwise radians).
  final bool deg;

  /// The function keys show their inverses.
  final bool inv;

  /// An evaluated result is on screen: the next operator continues from it,
  /// anything else starts a new expression.
  final bool fresh;

  /// Result of the last successful evaluation (`ans`); always finite.
  final double ans;

  /// Memory register; always finite.
  final double memory;

  final SciResult result;

  /// Full-precision form of the last result or preview, empty when none.
  final String lastRaw;

  /// Oldest first.
  final List<SciRecord> history;

  /// Position of the Up / Down recall; `history.length` is "past the newest".
  final int historyPos;

  /// The memory as the `M = ...` indicator shows it, null when it is zero.
  String? get memoryText => memory == 0 ? null : fmtCalc(memory);

  /// What Copy puts on the clipboard, null when there is nothing to copy.
  String? get copyText => lastRaw.isEmpty ? null : lastRaw;

  /// The records the history list shows, newest first.
  List<SciRecord> get shownHistory =>
      history.reversed.take(sciHistoryShown).toList();

  SciState copyWith({
    String? text,
    int? cursor,
    bool? deg,
    bool? inv,
    bool? fresh,
    double? ans,
    double? memory,
    SciResult? result,
    String? lastRaw,
    List<SciRecord>? history,
    int? historyPos,
  }) =>
      SciState(
        text: text ?? this.text,
        cursor: cursor ?? this.cursor,
        deg: deg ?? this.deg,
        inv: inv ?? this.inv,
        fresh: fresh ?? this.fresh,
        ans: ans ?? this.ans,
        memory: memory ?? this.memory,
        result: result ?? this.result,
        lastRaw: lastRaw ?? this.lastRaw,
        history: history ?? this.history,
        historyPos: historyPos ?? this.historyPos,
      );
}

/// A keypad key or a typed character that continues from a shown result
/// (Python `press` and `on_key`; the two lists differ there too).
const String _keypadOperators = '+−×÷-*/^%!';
const String _typedOperators = '+-*/^%!';

/// Python `_PLAIN`: a bare number needs no preview.
final RegExp _plainNumber = RegExp(r'^[\p{Nd}.,\s]+$', unicode: true);

/// Python `_FN_TAIL`: Backspace removes a function name as one unit.
final RegExp _functionTail = RegExp(
    r'(?:a?sin|a?cos|a?tan|ln|log2|log|sqrt|cbrt|abs|exp|floor|ceil|round)\($'
    r'|√\($');

/// The only way to the core evaluator: either a finite value or the message of
/// what went wrong. `calcEval` can return infinity (for the largest double),
/// which `fmtCalc` and `rawCalc` cannot format; that is "Result too large".
({double? value, String error}) _evaluate(String text, SciState s) {
  try {
    final value = calcEval(text, deg: s.deg, ans: s.ans);
    return value.isFinite
        ? (value: value, error: '')
        : (value: null, error: 'Result too large');
  } on CalcError catch (e) {
    return (value: null, error: e.message);
  }
}

/// Python `on_change`: the live preview of [s]. A shown result stays until the
/// expression changes.
SciState _previewed(SciState s) {
  if (s.fresh) return s;
  final text = s.text.trim();
  final value = text.isEmpty || _plainNumber.hasMatch(text)
      ? null
      : _evaluate(text, s).value;
  return value == null
      ? s.copyWith(result: SciResult.none, lastRaw: '')
      : s.copyWith(
          result: SciResult.preview(fmtCalc(value)),
          lastRaw: rawCalc(value),
        );
}

/// The text that turns [before] into [after] by one edit; empty for a pure
/// deletion.
String _insertedText(String before, String after) {
  final shortest = before.length < after.length ? before.length : after.length;
  var head = 0;
  while (head < shortest && before[head] == after[head]) {
    head++;
  }
  var tail = 0;
  while (tail < shortest - head &&
      before[before.length - 1 - tail] == after[after.length - 1 - tail]) {
    tail++;
  }
  return after.substring(head, after.length - tail);
}

/// State and actions of the scientific calculator. It lives for the whole
/// session. The history and the expression are saved as they change; opening
/// the calculator writes nothing.
class SciController extends Notifier<SciState> {
  @override
  SciState build() {
    final store = ref.read(keyValueStoreProvider);
    final history = decodeSciHistory(store.readString(sciHistoryKey));
    final text = decodeSciExpression(
      store.readString(calcInputsKey(sciInputsId)),
    );
    return _previewed(SciState(
      text: text,
      cursor: text.length,
      history: history,
      historyPos: history.length,
    ));
  }

  // ---- editing

  /// A keypad key that inserts [text] (Python `press`).
  void press(String text) {
    if (!state.fresh) {
      _insert(text);
    } else if (text == '1/(') {
      _replace('1/(ans');
    } else {
      final continues = text.isNotEmpty && _keypadOperators.contains(text[0]);
      _replace('${continues ? 'ans' : ''}$text');
    }
  }

  /// One of the keys that INV changes.
  void pressFunction(SciFunction f) => press(f.insertion(inv: state.inv));

  /// Inserts a number: memory recall or a history result (Python
  /// `insert_value`).
  void insertValue(String raw) => state.fresh ? _replace(raw) : _insert(raw);

  /// The text field changed by itself (hardware or soft keyboard, paste, cut,
  /// or only a moved cursor). Typing over a shown result starts a new
  /// expression, from `ans` for an operator; deleting edits the old one.
  void edited(String text, int cursor) {
    final at = cursor < 0 || cursor > text.length ? text.length : cursor;
    if (text == state.text) {
      if (at != state.cursor) state = state.copyWith(cursor: at);
      return;
    }
    if (state.fresh) {
      final typed = _insertedText(state.text, text);
      if (typed.isNotEmpty) {
        final continues = _typedOperators.contains(typed[0]);
        _replace('${continues ? 'ans' : ''}$typed');
        return;
      }
    }
    _change(text, at);
  }

  /// Backspace at the cursor (Python `back`).
  void backspace() {
    final text = state.text;
    final at = state.cursor;
    if (at <= 0) {
      state = state.copyWith(fresh: false);
      return;
    }
    final name = _functionTail.firstMatch(text.substring(0, at));
    var length = name == null ? 1 : name[0]!.length;
    // Never leave half of a surrogate pair behind.
    if (length == 1 && at > 1 && (text.codeUnitAt(at - 1) & 0xfc00) == 0xdc00) {
      length = 2;
    }
    _change(
      text.substring(0, at - length) + text.substring(at),
      at - length,
    );
  }

  /// AC: empties the expression. Memory, `ans`, DEG/RAD, INV and the history
  /// stay (Python `ac`, also its `clear`).
  void clear() => _replace('');

  // ---- evaluation

  /// `=` and Enter (Python `eq`). A blank expression does nothing. A failure
  /// shows its message and changes nothing else.
  void evaluate() {
    final text = state.text.trim();
    if (text.isEmpty) return;
    final (:value, :error) = _evaluate(text, state);
    if (value == null) {
      state = state.copyWith(result: SciResult.error(error));
      return;
    }
    final shown = fmtCalc(value);
    final raw = rawCalc(value);
    final history = appendSciRecord(
      state.history,
      SciRecord(expr: text, res: shown, raw: raw),
    );
    final added = !identical(history, state.history);
    state = state.copyWith(
      ans: value,
      fresh: true,
      result: SciResult.value(shown),
      lastRaw: raw,
      history: history,
      historyPos: history.length,
    );
    if (added) _saveHistory();
  }

  // ---- memory

  void memoryClear() => state = state.copyWith(memory: 0);

  void memoryRecall() => insertValue(rawCalc(state.memory));

  void memoryStore() => _remember((_, value) => value);

  void memoryAdd() => _remember((memory, value) => memory + value);

  void memorySubtract() => _remember((memory, value) => memory - value);

  /// Python `current_value` and the three keys that use it: the value of the
  /// expression, or `ans` when it is blank. Nothing changes when there is no
  /// value or the new memory would not be finite.
  void _remember(double Function(double memory, double value) combine) {
    final text = state.text.trim();
    final value = text.isEmpty ? state.ans : _evaluate(text, state).value;
    if (value == null) return;
    final next = combine(state.memory, value);
    if (next.isFinite) state = state.copyWith(memory: next);
  }

  // ---- toggles

  void toggleDeg() => state = _previewed(state.copyWith(deg: !state.deg));

  void toggleInv() => state = state.copyWith(inv: !state.inv);

  // ---- history

  /// Up (`-1`) and Down (`1`): walks the expressions of the history; past the
  /// newest the expression is empty (Python `recall`).
  void recall(int step) {
    final history = state.history;
    if (history.isEmpty) return;
    var at = state.historyPos + step;
    if (at < 0) at = 0;
    if (at > history.length) at = history.length;
    state = state.copyWith(historyPos: at);
    _replace(at == history.length ? '' : history[at].expr);
  }

  /// A tap on the expression of a history line (Python `load_expr`).
  void loadExpression(SciRecord record) => _replace(record.expr);

  /// A tap on the result of a history line.
  void insertResult(SciRecord record) => insertValue(record.raw);

  void clearHistory() {
    state = state.copyWith(history: const [], historyPos: 0);
    _saveHistory();
  }

  // ---- internals

  void _insert(String piece) {
    final at = state.cursor;
    _change(
      state.text.substring(0, at) + piece + state.text.substring(at),
      at + piece.length,
    );
  }

  /// A new expression, cursor at its end.
  void _replace(String text) => _change(text, text.length);

  /// Every change of the expression ends here.
  void _change(String text, int cursor) {
    final changed = text != state.text;
    state = _previewed(
      state.copyWith(text: text, cursor: cursor, fresh: false),
    );
    if (changed) {
      unawaited(
        ref.read(keyValueStoreProvider).writeString(
              calcInputsKey(sciInputsId),
              encodeSciExpression(text),
            ),
      );
    }
  }

  void _saveHistory() {
    unawaited(
      ref
          .read(keyValueStoreProvider)
          .writeString(sciHistoryKey, encodeSciHistory(state.history)),
    );
  }
}

final sciProvider =
    NotifierProvider<SciController, SciState>(SciController.new);
