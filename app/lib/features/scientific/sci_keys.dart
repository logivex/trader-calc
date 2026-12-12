/// The keypad of the scientific calculator: a port of the Python `KEYS`
/// table, without widgets. Captions are mathematical notation (MC, sin, x²,
/// AC) and are the same in every language.
library;

import 'package:flutter/foundation.dart';

import 'sci_controller.dart';

/// How a key is drawn (Python `KEYCOL` styles).
enum SciKeyKind {
  /// MC MR M+ M− MS.
  memory,

  /// sin, π, √, parentheses and the other function keys.
  function,

  /// Backspace and AC.
  clear,

  /// Digits and the decimal point.
  number,

  /// ÷ × − +.
  operator,

  /// The equals key.
  equals,
}

/// The keys that do something other than insert text.
enum SciKeyAction {
  memoryClear,
  memoryRecall,
  memoryAdd,
  memorySubtract,
  memoryStore,
  backspace,
  clear,
  evaluate,
}

@immutable
class SciKey {
  /// A key that inserts [text].
  const SciKey.insert(this.caption, this.kind, String this.text)
      : action = null,
        function = null;

  /// One of the keys that INV changes.
  const SciKey.function(SciFunction this.function)
      : caption = '',
        kind = SciKeyKind.function,
        text = null,
        action = null;

  /// A key that calls the calculator.
  const SciKey.action(this.caption, this.kind, SciKeyAction this.action)
      : text = null,
        function = null;

  final String caption;
  final SciKeyKind kind;

  /// What the key inserts, or null.
  final String? text;

  /// Set for the INV-sensitive keys.
  final SciFunction? function;

  /// Set for the keys that act.
  final SciKeyAction? action;

  /// The caption on the key; INV changes the function keys.
  String captionFor({required bool inv}) =>
      function?.label(inv: inv) ?? caption;

  /// A stable name of the key, whatever INV shows (used for widget keys).
  String get id => function?.name ?? caption;
}

/// Python `KEYS`, row by row.
const List<List<SciKey>> sciKeyRows = [
  [
    SciKey.action('MC', SciKeyKind.memory, SciKeyAction.memoryClear),
    SciKey.action('MR', SciKeyKind.memory, SciKeyAction.memoryRecall),
    SciKey.action('M+', SciKeyKind.memory, SciKeyAction.memoryAdd),
    SciKey.action('M−', SciKeyKind.memory, SciKeyAction.memorySubtract),
    SciKey.action('MS', SciKeyKind.memory, SciKeyAction.memoryStore),
  ],
  [
    SciKey.function(SciFunction.sin),
    SciKey.function(SciFunction.cos),
    SciKey.function(SciFunction.tan),
    SciKey.action('⌫', SciKeyKind.clear, SciKeyAction.backspace),
    SciKey.action('AC', SciKeyKind.clear, SciKeyAction.clear),
  ],
  [
    SciKey.insert('π', SciKeyKind.function, 'π'),
    SciKey.function(SciFunction.ln),
    SciKey.function(SciFunction.log),
    SciKey.insert('√', SciKeyKind.function, '√('),
    SciKey.insert('x²', SciKeyKind.function, '^2'),
  ],
  [
    SciKey.insert('e', SciKeyKind.function, 'e'),
    SciKey.insert('xʸ', SciKeyKind.function, '^'),
    SciKey.insert('1/x', SciKeyKind.function, '1/('),
    SciKey.insert('n!', SciKeyKind.function, '!'),
    SciKey.insert('|x|', SciKeyKind.function, 'abs('),
  ],
  [
    SciKey.insert('(', SciKeyKind.function, '('),
    SciKey.insert('7', SciKeyKind.number, '7'),
    SciKey.insert('8', SciKeyKind.number, '8'),
    SciKey.insert('9', SciKeyKind.number, '9'),
    SciKey.insert('÷', SciKeyKind.operator, '÷'),
  ],
  [
    SciKey.insert(')', SciKeyKind.function, ')'),
    SciKey.insert('4', SciKeyKind.number, '4'),
    SciKey.insert('5', SciKeyKind.number, '5'),
    SciKey.insert('6', SciKeyKind.number, '6'),
    SciKey.insert('×', SciKeyKind.operator, '×'),
  ],
  [
    SciKey.insert('%', SciKeyKind.function, '%'),
    SciKey.insert('1', SciKeyKind.number, '1'),
    SciKey.insert('2', SciKeyKind.number, '2'),
    SciKey.insert('3', SciKeyKind.number, '3'),
    SciKey.insert('−', SciKeyKind.operator, '−'),
  ],
  [
    SciKey.insert('Ans', SciKeyKind.function, 'ans'),
    SciKey.insert('0', SciKeyKind.number, '0'),
    SciKey.insert('.', SciKeyKind.number, '.'),
    SciKey.action('=', SciKeyKind.equals, SciKeyAction.evaluate),
    SciKey.insert('+', SciKeyKind.operator, '+'),
  ],
];

/// Notation of the status row above the expression (Python `deg_chip`,
/// `inv_chip`, `mem_lbl`): the same in every language, like the keys.
const String sciDegLabel = 'DEG';
const String sciRadLabel = 'RAD';
const String sciInvLabel = 'INV';

/// `M = 12`: the memory indicator, shown while the memory is not zero.
String sciMemoryLabel(String value) => 'M = $value';

/// What pressing [key] does to [calc].
void pressSciKey(SciController calc, SciKey key) {
  final function = key.function;
  if (function != null) {
    calc.pressFunction(function);
    return;
  }
  final action = key.action;
  if (action != null) {
    switch (action) {
      case SciKeyAction.memoryClear:
        calc.memoryClear();
      case SciKeyAction.memoryRecall:
        calc.memoryRecall();
      case SciKeyAction.memoryAdd:
        calc.memoryAdd();
      case SciKeyAction.memorySubtract:
        calc.memorySubtract();
      case SciKeyAction.memoryStore:
        calc.memoryStore();
      case SciKeyAction.backspace:
        calc.backspace();
      case SciKeyAction.clear:
        calc.clear();
      case SciKeyAction.evaluate:
        calc.evaluate();
    }
    return;
  }
  calc.press(key.text!);
}
