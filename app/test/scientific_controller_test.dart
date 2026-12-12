import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/features/calculators/calc_inputs_storage.dart';
import 'package:trader_calc_app/features/calculators/calc_providers.dart';
import 'package:trader_calc_app/features/scientific/sci_controller.dart';
import 'package:trader_calc_app/features/scientific/sci_history.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';
import 'package:trader_calc_app/l10n/messages_fa.dart';
import 'package:trader_calc_app/l10n/strings.dart';

/// A calculator over [store]: a second one is a new start of the app.
({ProviderContainer container, SciController sci}) _open(
  MemoryKeyValueStore store,
) {
  final container = ProviderContainer(
    overrides: [keyValueStoreProvider.overrideWithValue(store)],
  );
  addTearDown(container.dispose);
  return (container: container, sci: container.read(sciProvider.notifier));
}

class _Calc {
  _Calc([Map<String, String>? initial]) : store = MemoryKeyValueStore(initial) {
    final opened = _open(store);
    container = opened.container;
    sci = opened.sci;
  }

  final MemoryKeyValueStore store;
  late final ProviderContainer container;
  late final SciController sci;

  SciState get s => container.read(sciProvider);

  void keys(List<String> presses) => presses.forEach(sci.press);

  /// A fresh expression [text], evaluated.
  void run(String text) {
    sci.clear();
    sci.press(text);
    sci.evaluate();
  }

  List<SciRecord> get saved => decodeSciHistory(store.data[sciHistoryKey]);
}

/// Largest double: `calcEval` returns infinity for it.
const _toInfinity = '1.7976931348623157e308';

void main() {
  group('input', () {
    test('keys insert at the cursor and give a live preview', () {
      final c = _Calc()..keys(['2', '+', '3']);
      expect(c.s.text, '2+3');
      expect(c.s.cursor, 3);
      expect(c.s.result, const SciResult.preview('5'));
      expect(c.s.copyText, '5');

      c.sci.edited('2+3', 1);
      c.sci.press('0');
      expect(c.s.text, '20+3');
      expect(c.s.cursor, 2);
      expect(c.s.result, const SciResult.preview('23'));
    });

    test('a bare number or a broken expression has no preview', () {
      final c = _Calc();
      for (final text in ['', '1234', '1 000.5', '۱۲۳', '2+', 'abc']) {
        c.sci.edited(text, text.length);
        expect(c.s.result, SciResult.none, reason: text);
        expect(c.s.copyText, isNull, reason: text);
      }
    });

    test('backspace removes a function name as one unit', () {
      for (final name in ['sin(', 'asin(', 'ln(', 'log2(', 'sqrt(', '√(']) {
        final c = _Calc()..keys(['1', '+', name]);
        c.sci.backspace();
        expect(c.s.text, '1+', reason: name);
        expect(c.s.cursor, 2, reason: name);
      }
      final c = _Calc()..keys(['10^(']);
      c.sci.backspace();
      expect(c.s.text, '10^');
    });

    test('backspace works before the cursor and not at the start', () {
      final c = _Calc()..keys(['1', '2', '3']);
      c.sci.edited('123', 2);
      c.sci.backspace();
      expect(c.s.text, '13');
      expect(c.s.cursor, 1);
      c.sci.edited('13', 0);
      c.sci.backspace();
      expect(c.s.text, '13');
    });

    test('AC empties the expression and keeps memory, ans and history', () {
      final c = _Calc()..run('6*7');
      c.sci.memoryStore();
      c.sci.clear();
      expect(c.s.text, '');
      expect(c.s.result, SciResult.none);
      expect(c.s.copyText, isNull);
      expect(c.s.ans, 42);
      expect(c.s.memory, 42);
      expect(c.s.history, hasLength(1));
    });

    test('an out of range cursor is the end', () {
      final c = _Calc();
      c.sci.edited('12', -1);
      expect(c.s.cursor, 2);
    });
  });

  group('evaluate', () {
    test('sets ans, the result and the copy text', () {
      final c = _Calc()..keys(['1000', '×', '3']);
      c.sci.evaluate();
      expect(c.s.result, const SciResult.value('3,000'));
      expect(c.s.copyText, '3000');
      expect(c.s.ans, 3000);
      expect(c.s.fresh, isTrue);
      expect(c.s.text, '1000×3');
    });

    test('auto-closes brackets and reads ans', () {
      final c = _Calc()..run('2*(3+4');
      expect(c.s.ans, 14);
      c.run('ans+1');
      expect(c.s.ans, 15);
      c.sci.evaluate();
      expect(c.s.ans, 16);
    });

    test('a blank expression does nothing', () {
      final c = _Calc();
      c.sci.press('  ');
      c.sci.evaluate();
      expect(c.s.result, SciResult.none);
      expect(c.s.history, isEmpty);
    });

    test('an error shows its message and changes nothing else', () {
      final c = _Calc()..run('5');
      c.run('1/0');
      expect(c.s.result, const SciResult.error('Cannot divide by zero'));
      expect(c.s.ans, 5);
      expect(c.s.fresh, isFalse);
      expect(c.s.history, hasLength(1));
      c.sci.backspace();
      c.sci.press('4');
      expect(c.s.result, const SciResult.preview('0.25'));
    });

    test('an infinite value is Result too large, never formatted', () {
      final c = _Calc()..run('7');
      c.sci.clear();
      c.sci.press(_toInfinity);
      expect(c.s.result, SciResult.none);
      c.sci.evaluate();
      expect(c.s.result, const SciResult.error('Result too large'));
      expect(c.s.ans, 7);
      expect(c.s.history, hasLength(1));
    });
  });

  group('after a result', () {
    test('an operator continues from ans', () {
      for (final op in ['+', '−', '×', '÷', '^2', '%', '!']) {
        final c = _Calc()..run('3');
        c.sci.press(op);
        expect(c.s.text, 'ans$op', reason: op);
        expect(c.s.fresh, isFalse);
      }
    });

    test('anything else starts again; 1/x takes ans', () {
      final c = _Calc()..run('4');
      c.sci.press('7');
      expect(c.s.text, '7');

      c.run('4');
      c.sci.press('1/(');
      expect(c.s.text, '1/(ans');
      expect(c.s.cursor, 6);
      expect(c.s.result, const SciResult.preview('0.25'));
    });

    test('typing starts again, or continues from ans', () {
      final c = _Calc()..run('2+3');
      c.sci.edited('2+34', 4);
      expect(c.s.text, '4');

      c.run('2+3');
      c.sci.edited('2+3*', 4);
      expect(c.s.text, 'ans*');
      expect(c.s.cursor, 4);
    });

    test('deleting edits the old expression', () {
      final c = _Calc()..run('2+34');
      c.sci.edited('2+3', 3);
      expect(c.s.text, '2+3');
      expect(c.s.fresh, isFalse);
      expect(c.s.result, const SciResult.preview('5'));
    });

    test('moving the cursor keeps the result', () {
      final c = _Calc()..run('2+3');
      c.sci.edited('2+3', 1);
      expect(c.s.fresh, isTrue);
      expect(c.s.result, const SciResult.value('5'));
    });

    test('an inserted value replaces the expression', () {
      final c = _Calc()..run('2+3');
      c.sci.insertValue('9');
      expect(c.s.text, '9');
      c.sci.insertValue('8');
      expect(c.s.text, '98');
    });
  });

  group('angles and inverse', () {
    test('DEG is the default, RAD changes the preview', () {
      final c = _Calc()..keys(['sin(', '90']);
      expect(c.s.deg, isTrue);
      expect(c.s.result, const SciResult.preview('1'));
      c.sci.toggleDeg();
      expect(c.s.result, const SciResult.preview('0.893996663601'));
    });

    test('a shown result does not change with DEG / RAD', () {
      final c = _Calc()..run('sin(90');
      c.sci.toggleDeg();
      expect(c.s.deg, isFalse);
      expect(c.s.result, const SciResult.value('1'));
      c.sci.evaluate();
      expect(c.s.result, const SciResult.value('0.893996663601'));
    });

    test('INV swaps the function keys', () {
      final c = _Calc();
      c.sci.toggleInv();
      expect(c.s.inv, isTrue);
      const inserted = ['asin(', 'acos(', 'atan(', 'exp(', '10^('];
      for (final (i, f) in SciFunction.values.indexed) {
        c.sci.clear();
        c.sci.pressFunction(f);
        expect(c.s.text, inserted[i]);
      }
      c.sci.toggleInv();
      c.sci.clear();
      c.sci.pressFunction(SciFunction.log);
      expect(c.s.text, 'log(');
      expect(SciFunction.ln.label(inv: true), 'eˣ');
      expect(SciFunction.ln.label(inv: false), 'ln');
    });
  });

  group('memory', () {
    test('MS, M+, M-, MR and MC', () {
      final c = _Calc()..keys(['10']);
      expect(c.s.memoryText, isNull);
      c.sci.memoryStore();
      expect(c.s.memoryText, '10');
      c.sci.memoryAdd();
      expect(c.s.memory, 20);
      c.sci.clear();
      c.sci.press('2.5');
      c.sci.memorySubtract();
      expect(c.s.memory, 17.5);
      c.sci.clear();
      c.sci.memoryRecall();
      expect(c.s.text, '17.5');
      c.sci.memoryClear();
      expect(c.s.memory, 0);
      expect(c.s.memoryText, isNull);
    });

    test('a blank expression stands for ans', () {
      final c = _Calc()..run('8');
      c.sci.clear();
      c.sci.memoryAdd();
      expect(c.s.memory, 8);
    });

    test('a broken or infinite value leaves the memory alone', () {
      final c = _Calc()..keys(['3']);
      c.sci.memoryStore();
      for (final text in ['2+', '1/0', _toInfinity]) {
        c.sci.clear();
        c.sci.press(text);
        c.sci.memoryStore();
        c.sci.memoryAdd();
        c.sci.memorySubtract();
        expect(c.s.memory, 3, reason: text);
      }
    });

    test('a sum that overflows is not stored', () {
      final c = _Calc()..keys(['1e308']);
      c.sci.memoryStore();
      c.sci.memoryAdd();
      expect(c.s.memory, 1e308);
      expect(c.s.memoryText, '1e308');
    });
  });

  group('history', () {
    test('keeps expression, shown and raw result, and saves them', () {
      final c = _Calc()..run('1000*1.5');
      const record = SciRecord(expr: '1000*1.5', res: '1,500', raw: '1500');
      expect(c.s.history, [record]);
      expect(c.saved, [record]);
      expect(c.s.historyPos, 1);
    });

    test('skips only a consecutive duplicate', () {
      final c = _Calc()
        ..run('1+1')
        ..run('1+1')
        ..run('2+2')
        ..run('1+1');
      expect([for (final r in c.s.history) r.expr], ['1+1', '2+2', '1+1']);
    });

    test('keeps the last 200 and lists the newest 100 first', () {
      final c = _Calc();
      for (var i = 0; i < 205; i++) {
        c.run('$i+0');
      }
      expect(c.s.history, hasLength(200));
      expect(c.s.history.first.expr, '5+0');
      expect(c.saved, c.s.history);
      expect(c.s.shownHistory, hasLength(100));
      expect(c.s.shownHistory.first.expr, '204+0');
    });

    test('Up and Down recall expressions; past the newest is empty', () {
      final c = _Calc()
        ..run('1+1')
        ..run('2+2');
      c.sci.recall(-1);
      expect(c.s.text, '2+2');
      expect(c.s.result, const SciResult.preview('4'));
      c.sci.recall(-1);
      c.sci.recall(-1);
      expect(c.s.text, '1+1');
      c.sci.recall(1);
      c.sci.recall(1);
      expect(c.s.text, '');
      expect(c.s.historyPos, 2);
    });

    test('recall without history keeps the expression', () {
      final c = _Calc()..keys(['5']);
      c.sci.recall(-1);
      expect(c.s.text, '5');
    });

    test('a record gives back its expression or its result', () {
      final c = _Calc()..run('2+3');
      final record = c.s.history.single;
      c.sci.loadExpression(record);
      expect(c.s.text, '2+3');
      expect(c.s.fresh, isFalse);
      c.sci.press('+');
      c.sci.insertResult(record);
      expect(c.s.text, '2+3+5');
    });

    test('clear empties and saves', () {
      final c = _Calc()..run('2+3');
      c.sci.clearHistory();
      expect(c.s.history, isEmpty);
      expect(c.s.historyPos, 0);
      expect(c.saved, isEmpty);
    });
  });

  group('persistence', () {
    test('opening writes nothing', () {
      expect(_Calc().store.data, isEmpty);
    });

    test('history and expression come back; the rest starts fresh', () {
      final c = _Calc()..run('6*7');
      c.sci.memoryStore();
      c.sci.toggleDeg();
      c.sci.toggleInv();
      c.sci.clear();
      c.sci.press('ans+1');

      final again = _open(c.store);
      final s = again.container.read(sciProvider);
      expect(s.text, 'ans+1');
      expect(s.cursor, 5);
      expect(s.result, const SciResult.preview('1'));
      expect(s.history, c.s.history);
      expect(s.historyPos, 1);
      expect(s.ans, 0);
      expect(s.memory, 0);
      expect(s.deg, isTrue);
      expect(s.inv, isFalse);
    });

    test('a damaged store opens an empty calculator', () {
      for (final bad in ['', '{', '5', '"x"', 'null', '{"expr":5}']) {
        final c = _Calc({
          sciHistoryKey: bad,
          calcInputsKey(sciInputsId): bad,
        });
        expect(c.s.text, '', reason: bad);
        expect(c.s.history, isEmpty, reason: bad);
      }
    });

    test('damaged history entries are skipped', () {
      final c = _Calc({
        sciHistoryKey: '[1,{"expr":"a"},{"expr":1,"res":"1","raw":"1"},'
            '{"expr":"1+1","res":"2","raw":"2","extra":0}]',
      });
      expect(c.s.history, [const SciRecord(expr: '1+1', res: '2', raw: '2')]);
    });

    test('Reset all empties the expression and keeps the history', () {
      final c = _Calc()..run('2+3');
      c.container.read(resetAllInputsProvider)();
      expect(c.s.text, '');
      expect(c.s.history, hasLength(1));
      expect(
        decodeSciExpression(c.store.data[calcInputsKey(sciInputsId)]),
        '',
      );
    });
  });

  group('error texts', () {
    const causes = {
      ',': 'Empty',
      '2+*': 'Syntax error',
      'tan(90)': 'Undefined',
      '1/0': 'Cannot divide by zero',
      '171!': 'Result too large',
      'abc': 'Unknown name: abc',
      '(-1)!': 'Factorial needs a whole number >= 0',
      '(-8)^(1/3)': 'Invalid power',
      'sqrt(-1)': 'Invalid input',
    };
    final all = {
      ...causes,
      '${'(' * 200}1': 'Expression too complex',
    };

    test('every CalcError has an English and a Persian text', () {
      const en = S(Locale('en'));
      const fa = S(Locale('fa'));
      final persian = RegExp(r'[\u0600-\u06FF]');
      final c = _Calc();
      for (final MapEntry(key: expression, value: message) in all.entries) {
        c.run(expression);
        expect(c.s.result, SciResult.error(message), reason: expression);
        expect(en.calcError(message), message);
        expect(persian.hasMatch(fa.calcError(message)), isTrue,
            reason: message);
      }
      expect(all.length, faCalcErrors.length);
    });

    test('the unknown name stays left to right in Persian', () {
      expect(
        const S(Locale('fa')).calcError('Unknown name: abc'),
        'نام ناشناخته: \u2066abc\u2069',
      );
    });
  });
}
