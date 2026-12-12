import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calc_inputs_storage.dart';
import 'package:trader_calc_app/features/calculators/calc_providers.dart';
import 'package:trader_calc_app/features/scientific/sci_controller.dart';
import 'package:trader_calc_app/features/scientific/sci_history.dart';
import 'package:trader_calc_app/features/scientific/sci_history_view.dart';
import 'package:trader_calc_app/features/scientific/sci_keypad.dart';
import 'package:trader_calc_app/features/scientific/sci_keys.dart';
import 'package:trader_calc_app/features/scientific/sci_screen.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/shell/nav_rail.dart';
import 'package:trader_calc_app/shell/nav_section.dart';
import 'package:trader_calc_app/shell/workspace.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/metrics.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_core/trader_core.dart';

const _locales = [Locale('en'), Locale('fa')];
const _widths = [360.0, 840.0, 1280.0];

/// Pointer-device density (key height 36, row height 28), like the desktop
/// targets.
final _linux = TargetPlatformVariant.only(TargetPlatform.linux);

void _size(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

ThemeData _theme(Locale locale) => buildTheme(Brightness.dark, locale)
    .copyWith(platform: TargetPlatform.linux);

Widget _app(Locale locale, Widget home) => MaterialApp(
      locale: locale,
      supportedLocales: _locales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _theme(locale),
      darkTheme: _theme(locale),
      home: home,
    );

/// The screen on its own, over [saved] (the key-value store of a start).
Future<ProviderContainer> _pumpScreen(
  WidgetTester tester,
  Locale locale, {
  double width = 1280,
  Map<String, String>? saved,
}) async {
  _size(tester, width);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localeProvider.overrideWith((ref) => locale),
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore(saved)),
      ],
      child: _app(locale, const Scaffold(body: SciScreen())),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(SciScreen)));
}

/// The whole app, with the Scientific section opened from the navigation.
Future<void> _pumpShell(
  WidgetTester tester,
  Locale locale,
  double width,
) async {
  _size(tester, width);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [localeProvider.overrideWith((ref) => locale)],
      child: const TraderCalcApp(),
    ),
  );
  await tester.pumpAndSettle();
  final s = S(locale);
  final target = width < 840
      ? find.text(NavSection.scientific.shortLabel(s))
      : find.descendant(
          of: find.byType(NavRail),
          matching: find.text(s.navScientific),
        );
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Collects what the screen puts on the clipboard.
List<String> _captureClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(() => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));
  return copied;
}

Finder get _field => find.byKey(SciScreen.fieldKey);

String _fieldText(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!.text;

Finder _key(String id) => find.byKey(SciKeypad.keyOf(id));

Future<void> _tapKeys(WidgetTester tester, List<String> ids) async {
  for (final id in ids) {
    await tester.tap(_key(id));
    await tester.pump();
  }
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_field, text);
  await tester.pump();
}

Future<void> _enter(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pump();
}

/// Types [text] and presses Enter.
Future<void> _run(WidgetTester tester, String text) async {
  await _type(tester, text);
  await _enter(tester);
}

Text _result(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(SciScreen.resultKey));

TraderColors _colors(WidgetTester tester) =>
    tester.element(find.byType(SciScreen)).colors;

void main() {
  test('the key table has 8 rows of 5 keys and no key twice', () {
    expect(sciKeyRows.length, 8);
    for (final row in sciKeyRows) {
      expect(row.length, 5);
    }
    final ids = [for (final row in sciKeyRows) ...row.map((k) => k.id)];
    expect(ids.toSet().length, ids.length);
    expect(ids.length, 40);
  });

  for (final locale in _locales) {
    final tag = locale.languageCode;
    final s = S(locale);
    final fa = locale.languageCode == 'fa';

    group('layout ($tag)', () {
      for (final width in _widths) {
        testWidgets('$width: the section opens, nothing overflows',
            (tester) async {
          await _pumpShell(tester, locale, width);

          expect(tester.takeException(), isNull);
          expect(find.byType(SciScreen), findsOneWidget);
          expect(find.byType(SectionPlaceholder), findsNothing);
          expect(
            find.descendant(
              of: find.byType(SciScreen),
              matching: find.text(s.navScientific),
            ),
            findsOneWidget,
          );
          expect(find.text(s.sciSubtitle), findsOneWidget);
          expect(_field, findsOneWidget);
          expect(find.byKey(SciScreen.resultKey), findsNothing);
          expect(find.byKey(SciScreen.copyKey), findsOneWidget);
          for (final row in sciKeyRows) {
            for (final key in row) {
              expect(_key(key.id), findsOneWidget, reason: key.id);
            }
          }
          expect(find.text(s.sciHistory), findsOneWidget);
          expect(find.text(s.sciHistoryEmpty), findsOneWidget);
        }, variant: _linux);

        testWidgets('$width: keypad and expression stay left to right',
            (tester) async {
          await _pumpShell(tester, locale, width);

          for (final ids in [
            ['MC', 'MR', 'M+', 'M−', 'MS'],
            ['7', '8', '9', '÷'],
            ['0', '.', '=', '+'],
          ]) {
            for (var i = 1; i < ids.length; i++) {
              expect(
                tester.getCenter(_key(ids[i])).dx,
                greaterThan(tester.getCenter(_key(ids[i - 1])).dx),
                reason: '${ids[i - 1]} before ${ids[i]}',
              );
            }
          }
          // Digits go down the rows: 7 above 4 above 1.
          expect(tester.getCenter(_key('7')).dy,
              lessThan(tester.getCenter(_key('4')).dy));
          expect(tester.getCenter(_key('4')).dy,
              lessThan(tester.getCenter(_key('1')).dy));

          expect(
            Directionality.of(tester.element(_key('7'))),
            TextDirection.ltr,
          );
          expect(tester.widget<TextField>(_field).textDirection,
              TextDirection.ltr);
          expect(tester.widget<TextField>(_field).textAlign, TextAlign.right);
          // The header follows the language.
          expect(
            Directionality.of(tester.element(find.byKey(SciScreen.copyKey))),
            fa ? TextDirection.rtl : TextDirection.ltr,
          );
        }, variant: _linux);

        testWidgets('$width: panes: side by side from 640, else stacked',
            (tester) async {
          await _pumpShell(tester, locale, width);

          final keypad = tester.getRect(find.byKey(SciScreen.keypadKey));
          final history = tester.getRect(find.byKey(SciScreen.historyKey));
          final window = tester.getRect(find.byType(SciScreen));
          expect(keypad.width, lessThanOrEqualTo(Metrics.sciCalcMaxWidth));
          expect(history.width, lessThanOrEqualTo(Metrics.sciHistoryMaxWidth));
          expect(keypad.left, greaterThanOrEqualTo(window.left));
          expect(keypad.right, lessThanOrEqualTo(window.right));
          expect(history.right, lessThanOrEqualTo(window.right + 0.01));

          if (width < 840) {
            // Workspace under 640: one column, history under the keypad.
            expect(history.top, greaterThanOrEqualTo(keypad.bottom - 0.01));
            expect(keypad.width, greaterThan(250));
          } else if (fa) {
            // Mirrored: the keypad at the inline-start, which is the right.
            expect(history.right, lessThanOrEqualTo(keypad.left + 0.01));
          } else {
            expect(history.left, greaterThanOrEqualTo(keypad.right - 0.01));
          }
          if (width == 1280) {
            // Nothing stretches: both panes keep their widths.
            expect(keypad.width, Metrics.sciCalcMaxWidth);
            expect(history.width, Metrics.sciHistoryMaxWidth);
          }
        }, variant: _linux);

        testWidgets('$width: a long result and a long error do not overflow',
            (tester) async {
          await _pumpShell(tester, locale, width);

          await _type(tester, '1/3');
          expect(_result(tester).data, '0.333333333333');
          await _type(tester, '123456789012345*987654321');
          await _enter(tester);
          expect(tester.takeException(), isNull);
          expect(find.byKey(SciScreen.resultKey), findsOneWidget);

          await _run(tester, '1/0');
          expect(tester.takeException(), isNull);
          expect(
              find.text(s.calcError('Cannot divide by zero')), findsOneWidget);
        }, variant: _linux);
      }
    });

    group('keypad ($tag)', () {
      testWidgets('keys type into the field and show the live value',
          (tester) async {
        final container = await _pumpScreen(tester, locale);
        final colors = _colors(tester);

        await _tapKeys(tester, ['2', '+', '3']);

        expect(_fieldText(tester), '2+3');
        expect(container.read(sciProvider).text, '2+3');
        expect(_result(tester).data, '5');
        // The live value is dim; the result of = is accent.
        expect(_result(tester).style?.color, colors.textDim);

        await _tapKeys(tester, ['=']);
        expect(_result(tester).data, '5');
        expect(_result(tester).style?.color, colors.accent);
        expect(_fieldText(tester), '2+3');
        expect(container.read(sciProvider).history.length, 1);
      }, variant: _linux);

      testWidgets('the keys do not take the focus from the field',
          (tester) async {
        await _pumpScreen(tester, locale);
        final focus = tester.widget<TextField>(_field).focusNode!;
        expect(focus.hasFocus, isTrue);

        await _tapKeys(tester, ['7', '×']);
        expect(focus.hasFocus, isTrue);
        await tester.tap(find.text('DEG'));
        await tester.pump();
        expect(focus.hasFocus, isTrue);
        await tester.tap(find.text('INV'));
        await tester.pump();
        expect(focus.hasFocus, isTrue);
      }, variant: _linux);

      testWidgets('an operator after = continues from ans; a digit starts new',
          (tester) async {
        await _pumpScreen(tester, locale);

        await _tapKeys(tester, ['2', '+', '3', '=', '×', '2']);
        expect(_fieldText(tester), 'ans×2');
        expect(_result(tester).data, '10');

        await _tapKeys(tester, ['=', '7']);
        expect(_fieldText(tester), '7');
      }, variant: _linux);

      testWidgets('backspace removes a function name as one unit',
          (tester) async {
        await _pumpScreen(tester, locale);

        await _tapKeys(tester, ['1', '+', 'sin', 'x²']);
        expect(_fieldText(tester), '1+sin(^2');
        await _tapKeys(tester, ['⌫', '⌫']);
        expect(_fieldText(tester), '1+sin(');
        await _tapKeys(tester, ['⌫']);
        expect(_fieldText(tester), '1+');

        await _type(tester, '1+ln(');
        await _tapKeys(tester, ['⌫']);
        expect(_fieldText(tester), '1+');
        await _tapKeys(tester, ['AC']);
        expect(_fieldText(tester), '');
        expect(find.byKey(SciScreen.resultKey), findsNothing);
      }, variant: _linux);

      testWidgets('INV changes the captions and what the keys insert',
          (tester) async {
        await _pumpScreen(tester, locale);

        for (final f in SciFunction.values) {
          expect(find.text(f.label(inv: false)), findsOneWidget);
          expect(find.text(f.label(inv: true)), findsNothing);
        }
        await tester.tap(find.text('INV'));
        await tester.pump();
        for (final f in SciFunction.values) {
          expect(
            find.descendant(
              of: _key(f.name),
              matching: find.text(f.label(inv: true)),
            ),
            findsOneWidget,
            reason: f.name,
          );
        }
        await _tapKeys(tester, ['sin', 'ln', 'log']);
        expect(_fieldText(tester), 'asin(exp(10^(');

        await tester.tap(find.text('INV'));
        await tester.pump();
        expect(find.text('sin'), findsOneWidget);
      }, variant: _linux);

      testWidgets('DEG and RAD change the angle unit', (tester) async {
        await _pumpScreen(tester, locale);

        await _type(tester, 'sin(90)');
        expect(_result(tester).data, '1');

        await tester.tap(find.text('RAD'));
        await tester.pump();
        expect(
          _result(tester).data,
          fmtCalc(calcEval('sin(90)', deg: false, ans: 0)),
        );

        await tester.tap(find.text('DEG'));
        await tester.pump();
        expect(_result(tester).data, '1');
      }, variant: _linux);

      testWidgets('memory keys store, add, subtract, recall and clear',
          (tester) async {
        await _pumpScreen(tester, locale);
        expect(find.byKey(SciScreen.memoryKey), findsNothing);

        await _type(tester, '5');
        await _tapKeys(tester, ['MS']);
        expect(
          tester.widget<Text>(find.byKey(SciScreen.memoryKey)).data,
          sciMemoryLabel('5'),
        );

        await _type(tester, '2+3');
        await _tapKeys(tester, ['M+']);
        expect(
          tester.widget<Text>(find.byKey(SciScreen.memoryKey)).data,
          sciMemoryLabel('10'),
        );
        await _tapKeys(tester, ['M−']);
        await _tapKeys(tester, ['M−']);
        expect(find.byKey(SciScreen.memoryKey), findsNothing);

        await _type(tester, '4');
        await _tapKeys(tester, ['MS', 'AC', 'MR']);
        expect(_fieldText(tester), '4');
        await _tapKeys(tester, ['MC']);
        expect(find.byKey(SciScreen.memoryKey), findsNothing);
      }, variant: _linux);

      testWidgets('the equals key is the only filled control', (tester) async {
        await _pumpScreen(tester, locale);
        final colors = _colors(tester);

        Color? fillOf(String id) {
          final box = tester.widget<AnimatedContainer>(find.descendant(
            of: _key(id),
            matching: find.byType(AnimatedContainer),
          ));
          return (box.decoration as BoxDecoration?)?.color;
        }

        expect(fillOf('='), colors.accent);
        for (final row in sciKeyRows) {
          for (final key in row) {
            if (key.id == '=') continue;
            expect(fillOf(key.id)?.a, 0, reason: key.id);
          }
        }
        expect(
          tester
              .widget<Text>(find.descendant(
                of: _key('='),
                matching: find.text('='),
              ))
              .style
              ?.color,
          colors.onAccent,
        );
      }, variant: _linux);
    });

    group('keyboard ($tag)', () {
      testWidgets('Enter evaluates and records the calculation',
          (tester) async {
        final container = await _pumpScreen(tester, locale);

        await _type(tester, '2+3');
        expect(container.read(sciProvider).history, isEmpty);

        await _enter(tester);
        expect(_result(tester).data, '5');
        expect(_result(tester).style?.color, _colors(tester).accent);
        expect(container.read(sciProvider).history, [
          const SciRecord(expr: '2+3', res: '5', raw: '5'),
        ]);
        expect(find.byKey(SciHistoryView.expressionKey(0)), findsOneWidget);
        expect(find.text('= 5'), findsOneWidget);
        // The expression stays in the field.
        expect(_fieldText(tester), '2+3');
      }, variant: _linux);

      testWidgets('numpad Enter evaluates too', (tester) async {
        final container = await _pumpScreen(tester, locale);

        await _type(tester, '6*7');
        await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
        await tester.pump();
        expect(container.read(sciProvider).result, const SciResult.value('42'));
      }, variant: _linux);

      testWidgets('Enter on a bad expression shows the message, no history',
          (tester) async {
        final container = await _pumpScreen(tester, locale);

        await _run(tester, '1/0');
        final shown = s.calcError('Cannot divide by zero');
        expect(_result(tester).data, shown);
        expect(_result(tester).style?.color, _colors(tester).warn);
        expect(_result(tester).textDirection,
            fa ? TextDirection.rtl : TextDirection.ltr);
        expect(container.read(sciProvider).history, isEmpty);
        if (fa) expect(shown, isNot('Cannot divide by zero'));

        // Fixing the expression takes the message away.
        await _type(tester, '1/2');
        expect(_result(tester).data, '0.5');
      }, variant: _linux);

      testWidgets('Up and Down recall the earlier expressions', (tester) async {
        await _pumpScreen(tester, locale);
        for (final e in ['1+1', '2+2', '3+3']) {
          await _run(tester, e);
        }

        Future<void> press(LogicalKeyboardKey key) async {
          await tester.sendKeyEvent(key);
          await tester.pump();
        }

        await press(LogicalKeyboardKey.arrowUp);
        expect(_fieldText(tester), '3+3');
        await press(LogicalKeyboardKey.arrowUp);
        expect(_fieldText(tester), '2+2');
        await press(LogicalKeyboardKey.arrowUp);
        await press(LogicalKeyboardKey.arrowUp);
        expect(_fieldText(tester), '1+1');
        await press(LogicalKeyboardKey.arrowDown);
        expect(_fieldText(tester), '2+2');
        await press(LogicalKeyboardKey.arrowDown);
        await press(LogicalKeyboardKey.arrowDown);
        // Past the newest: empty.
        expect(_fieldText(tester), '');
        await press(LogicalKeyboardKey.arrowDown);
        expect(_fieldText(tester), '');
        // A recalled expression is live again.
        await press(LogicalKeyboardKey.arrowUp);
        expect(_result(tester).data, '6');
        expect(_result(tester).style?.color, _colors(tester).textDim);
      }, variant: _linux);

      testWidgets('Up with no history does nothing', (tester) async {
        await _pumpScreen(tester, locale);
        await _type(tester, '2+2');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
        expect(_fieldText(tester), '2+2');
      }, variant: _linux);

      testWidgets('Esc clears the expression, memory and history stay',
          (tester) async {
        final container = await _pumpScreen(tester, locale);
        await _run(tester, '2+3');
        await _tapKeys(tester, ['MS']);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(_fieldText(tester), '');
        expect(find.byKey(SciScreen.resultKey), findsNothing);
        expect(container.read(sciProvider).history.length, 1);
        expect(find.byKey(SciScreen.memoryKey), findsOneWidget);
      }, variant: _linux);

      testWidgets('typing over a result starts a new expression',
          (tester) async {
        await _pumpScreen(tester, locale);

        await _run(tester, '2+3');
        await _type(tester, '2+3+');
        expect(_fieldText(tester), 'ans+');

        await _type(tester, 'ans+4');
        await _enter(tester);
        expect(_result(tester).data, '9');
        await _type(tester, 'ans+47');
        expect(_fieldText(tester), '7');
      }, variant: _linux);
    });

    group('history ($tag)', () {
      testWidgets(
          'lists the newest first; an expression loads, a result inserts',
          (tester) async {
        final container = await _pumpScreen(tester, locale);
        await _run(tester, '2+3');
        await _run(tester, '10/4');

        expect(
          tester
              .widget<Text>(find.descendant(
                of: find.byKey(SciHistoryView.expressionKey(0)),
                matching: find.byType(Text),
              ))
              .data,
          '10/4',
        );
        expect(find.text('= 2.5'), findsOneWidget);
        expect(find.text('= 5'), findsOneWidget);

        // A result is inserted: after Enter it replaces the shown expression.
        await tester.tap(find.byKey(SciHistoryView.resultKey(1)));
        await tester.pump();
        expect(_fieldText(tester), '5');

        // An expression is loaded in place of the current one.
        await tester.tap(find.byKey(SciHistoryView.expressionKey(1)));
        await tester.pump();
        expect(_fieldText(tester), '2+3');

        // Not fresh any more: a result goes in at the caret.
        await tester.tap(find.byKey(SciHistoryView.resultKey(0)));
        await tester.pump();
        expect(_fieldText(tester), '2+32.5');
        expect(container.read(sciProvider).history.length, 2);
        // The field keeps the focus.
        expect(tester.widget<TextField>(_field).focusNode!.hasFocus, isTrue);
      }, variant: _linux);

      testWidgets('Clear empties the list and shows one line', (tester) async {
        final container = await _pumpScreen(tester, locale);
        await _run(tester, '2+3');
        expect(find.byKey(SciHistoryView.emptyKey), findsNothing);

        await tester.tap(find.byKey(SciHistoryView.clearKey));
        await tester.pump();
        expect(container.read(sciProvider).history, isEmpty);
        expect(find.byKey(SciHistoryView.emptyKey), findsOneWidget);
        expect(find.text(s.sciHistoryEmpty), findsOneWidget);
        // The expression in the field is not touched.
        expect(_fieldText(tester), '2+3');
      }, variant: _linux);

      testWidgets('the records are left to right in both languages',
          (tester) async {
        await _pumpScreen(tester, locale);
        await _run(tester, '2+3');

        final record = tester.widget<Text>(find.descendant(
          of: find.byKey(SciHistoryView.resultKey(0)),
          matching: find.byType(Text),
        ));
        expect(record.textDirection, TextDirection.ltr);
        expect(record.textAlign, TextAlign.right);
      }, variant: _linux);
    });

    group('copy ($tag)', () {
      testWidgets('Copy result puts the full-precision result on the clipboard',
          (tester) async {
        final copied = _captureClipboard(tester);
        await _pumpScreen(tester, locale);
        await _type(tester, '1000000/7');
        expect(find.text(s.copyResult), findsOneWidget);

        await tester.tap(find.byKey(SciScreen.copyKey));
        await tester.pump();
        expect(copied, [rawCalc(1000000 / 7)]);
        expect(find.text(s.copiedLabel), findsOneWidget);

        await tester
            .pump(Metrics.copiedMark + const Duration(milliseconds: 50));
        expect(find.text(s.copyResult), findsOneWidget);
      }, variant: _linux);

      testWidgets('with nothing to copy it says so and copies nothing',
          (tester) async {
        final copied = _captureClipboard(tester);
        await _pumpScreen(tester, locale);

        await tester.tap(find.byKey(SciScreen.copyKey));
        await tester.pump();
        expect(copied, isEmpty);
        expect(find.text(s.sciNothingToCopy), findsOneWidget);
        await tester
            .pump(Metrics.copiedMark + const Duration(milliseconds: 50));
        expect(find.text(s.copyResult), findsOneWidget);
      }, variant: _linux);

      testWidgets('a shown result is copied too', (tester) async {
        final copied = _captureClipboard(tester);
        await _pumpScreen(tester, locale);
        await _run(tester, '2+3');

        await tester.tap(find.byKey(SciScreen.copyKey));
        await tester
            .pump(Metrics.copiedMark + const Duration(milliseconds: 50));
        expect(copied, ['5']);
      }, variant: _linux);
    });

    group('saved state ($tag)', () {
      testWidgets('the saved expression and history are shown on start',
          (tester) async {
        const record = SciRecord(expr: '2*21', res: '42', raw: '42');
        await _pumpScreen(
          tester,
          locale,
          saved: {
            calcInputsKey(sciInputsId): encodeSciExpression('3+4'),
            sciHistoryKey: encodeSciHistory(const [record]),
          },
        );

        expect(_fieldText(tester), '3+4');
        expect(_result(tester).data, '7');
        expect(find.byKey(SciHistoryView.expressionKey(0)), findsOneWidget);
        expect(find.text('= 42'), findsOneWidget);
        expect(find.byKey(SciHistoryView.emptyKey), findsNothing);
      }, variant: _linux);

      testWidgets('Reset all inputs empties the field', (tester) async {
        final container = await _pumpScreen(
          tester,
          locale,
          saved: {calcInputsKey(sciInputsId): encodeSciExpression('3+4')},
        );
        expect(_fieldText(tester), '3+4');

        container.read(resetAllInputsProvider)();
        await tester.pump();
        expect(_fieldText(tester), '');
        expect(find.byKey(SciScreen.resultKey), findsNothing);
      }, variant: _linux);

      testWidgets('leaving the section and coming back keeps the expression',
          (tester) async {
        await _pumpShell(tester, locale, 1280);
        await _type(tester, '8*8');
        await _enter(tester);

        await tester.tap(find.descendant(
          of: find.byType(NavRail),
          matching: find.text(s.navSettings),
        ));
        await tester.pumpAndSettle();
        expect(find.byType(SciScreen), findsNothing);

        await tester.tap(find.descendant(
          of: find.byType(NavRail),
          matching: find.text(s.navScientific),
        ));
        await tester.pumpAndSettle();
        expect(_fieldText(tester), '8*8');
        expect(find.text('= 64'), findsOneWidget);
      }, variant: _linux);
    });

    group('design ($tag)', () {
      for (final width in _widths) {
        testWidgets('$width: no icons, boxes or Material controls',
            (tester) async {
          await _pumpShell(tester, locale, width);

          expect(find.byType(Icon), findsNothing);
          expect(find.byType(ImageIcon), findsNothing);
          expect(find.byType(InkWell), findsNothing);
          expect(find.byType(ListTile), findsNothing);
          expect(find.byType(Card), findsNothing);
          expect(find.byType(ElevatedButton), findsNothing);
          expect(find.byType(FilledButton), findsNothing);
          expect(find.byType(Chip), findsNothing);
          expect(find.byType(AlertDialog), findsNothing);
          expect(find.byType(Switch), findsNothing);

          // Square corners, no shadow, in the whole screen.
          final screen = find.byType(SciScreen);
          final decorated = find.descendant(
            of: screen,
            matching: find.byType(DecoratedBox),
          );
          for (final box in tester.widgetList<DecoratedBox>(decorated)) {
            final d = box.decoration;
            if (d is BoxDecoration) {
              expect(d.boxShadow, isNull);
              expect(d.gradient, isNull);
              expect(d.shape, BoxShape.rectangle);
            }
          }
        }, variant: _linux);
      }

      testWidgets('keys and rows use the token heights', (tester) async {
        await _pumpScreen(tester, locale);

        expect(
          tester.getSize(_key('7')).height,
          Metrics.sciKeyPointer,
        );
        // Five equal keys across the keypad.
        final keypad = tester.getSize(find.byKey(SciKeypad.keyOf('MC')));
        expect(keypad.width, greaterThan(40));
        expect(
          tester.getSize(find.byKey(SciHistoryView.clearKey)).height,
          Metrics.rowPointer,
        );
      }, variant: _linux);
    });

    group('texts ($tag)', () {
      test('every new string is written for this language', () {
        final texts = [
          s.sciSubtitle,
          s.sciExpression,
          s.sciHistory,
          s.sciHistoryHint,
          s.sciHistoryEmpty,
          s.copyResult,
          s.sciNothingToCopy,
          s.sciBackspace,
          s.sciEquals,
        ];
        final persian = RegExp(r'[\u0600-\u06FF]');
        for (final t in texts) {
          expect(t.trim(), isNotEmpty);
          expect(persian.hasMatch(t), fa, reason: t);
        }
        expect(texts.toSet().length, texts.length);
      });
    });
  }

  test('the Persian sub-title isolates its Latin examples', () {
    const fa = S(Locale('fa'));
    expect(fa.sciSubtitle, contains('\u2066200 + 10%\u2069'));
    expect(fa.sciSubtitle, contains('\u20662pi\u2069'));
  });

  test('the English sub-title is the Python one', () {
    const en = S(Locale('en'));
    expect(
      en.sciSubtitle,
      'Scientific calculator with live preview, memory and history. '
      'Try 200 + 10% or 2pi.',
    );
  });
}
