import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/settings/settings_screen.dart';
import 'package:trader_calc_app/features/shortcuts/app_commands.dart';
import 'package:trader_calc_app/features/shortcuts/command_palette.dart';
import 'package:trader_calc_app/l10n/strings.dart';

final _linux = TargetPlatformVariant.only(TargetPlatform.linux);

AppCommand? _command(
  LogicalKeyboardKey key, {
  bool control = true,
  bool meta = false,
  bool shift = false,
  bool alt = false,
  bool mac = false,
}) =>
    commandForKey(key,
        control: control, meta: meta, shift: shift, alt: alt, mac: mac);

Future<void> _pump(WidgetTester tester, Locale locale) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [localeProvider.overrideWith((ref) => locale)],
      child: const TraderCalcApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _ctrl(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Finder _screen(String id) => find.byKey(ValueKey('calc-$id'));

TextEditingController _firstField(WidgetTester tester) => tester
    .widget<TextField>(find
        .descendant(
          of: find.byType(CalculatorScreen),
          matching: find.byType(TextField),
        )
        .first)
    .controller!;

void main() {
  group('shortcut table', () {
    test('Mod keys', () {
      expect(_command(LogicalKeyboardKey.keyP), (CommandKind.palette, 0));
      expect(_command(LogicalKeyboardKey.keyK), (CommandKind.palette, 0));
      expect(_command(LogicalKeyboardKey.digit1), (CommandKind.calculator, 0));
      expect(_command(LogicalKeyboardKey.digit0), (CommandKind.calculator, 9));
      expect(_command(LogicalKeyboardKey.keyL), (CommandKind.clear, 0));
      expect(_command(LogicalKeyboardKey.comma), (CommandKind.settings, 0));
      expect(_command(LogicalKeyboardKey.keyC, shift: true),
          (CommandKind.copy, 0));
      // Plain Ctrl+C stays the text field's copy.
      expect(_command(LogicalKeyboardKey.keyC), isNull);
      expect(_command(LogicalKeyboardKey.keyP, control: false), isNull);
      // AltGr arrives as Ctrl+Alt.
      expect(_command(LogicalKeyboardKey.keyL, alt: true), isNull);
    });

    test('macOS uses Cmd, but Ctrl+Tab stays Ctrl', () {
      expect(_command(LogicalKeyboardKey.keyP, mac: true), isNull);
      expect(
        _command(LogicalKeyboardKey.keyP,
            control: false, meta: true, mac: true),
        (CommandKind.palette, 0),
      );
      expect(
          _command(LogicalKeyboardKey.tab, mac: true), (CommandKind.next, 0));
      expect(_command(LogicalKeyboardKey.tab, shift: true),
          (CommandKind.previous, 0));
    });

    test('labels', () {
      expect(shortcutKeys((CommandKind.calculator, 9), mac: false), ['Ctrl+0']);
      expect(shortcutKeys((CommandKind.copy, 0), mac: true), ['⇧⌘C']);
    });

    test('the filter needs every word', () {
      final items = <PaletteItem>[
        (label: 'Go to - Position size', hint: '', run: () {}),
        (label: 'Go to - Pivot points', hint: '', run: () {}),
      ];
      expect(filterPalette(items, ' SIZE  go '), [items.first]);
      expect(filterPalette(items, ''), items);
      expect(filterPalette(items, 'size pivot'), isEmpty);
    });
  });

  for (final locale in const [Locale('en'), Locale('fa')]) {
    final s = S(locale);
    final tag = locale.languageCode;

    testWidgets('palette: filter and Enter, Esc ($tag)', (tester) async {
      await _pump(tester, locale);
      await _ctrl(tester, LogicalKeyboardKey.keyP);
      expect(find.byType(CommandPalette), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(CommandPalette), findsNothing);

      await _ctrl(tester, LogicalKeyboardKey.keyK);
      await tester.enterText(
          find.byKey(CommandPalette.fieldKey), s.calcTitle('liq'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(CommandPalette), findsNothing);
      expect(_screen('liq'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: _linux);

    testWidgets('Ctrl+, lists the shortcuts ($tag)', (tester) async {
      await _pump(tester, locale);
      await _ctrl(tester, LogicalKeyboardKey.comma);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text(s.shortcutsTitle), findsOneWidget);
      expect(find.text('Ctrl+Shift+C'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: _linux);
  }

  testWidgets('number, next and previous open calculators', (tester) async {
    await _pump(tester, const Locale('en'));
    await _ctrl(tester, LogicalKeyboardKey.digit3);
    expect(_screen('size'), findsOneWidget);
    await _ctrl(tester, LogicalKeyboardKey.bracketRight);
    expect(_screen('scale'), findsOneWidget);
    await _ctrl(tester, LogicalKeyboardKey.tab, shift: true);
    expect(_screen('size'), findsOneWidget);
    await _ctrl(tester, LogicalKeyboardKey.digit1);
    await _ctrl(tester, LogicalKeyboardKey.bracketLeft);
    expect(_screen('pivot'), findsOneWidget);
  }, variant: _linux);

  testWidgets('Ctrl+L clears and Ctrl+Shift+C copies', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    const s = S(Locale('en'));
    await _pump(tester, const Locale('en'));
    final initial = _firstField(tester).text;

    await tester.enterText(
      find
          .descendant(
            of: find.byType(CalculatorScreen),
            matching: find.byType(TextField),
          )
          .first,
      '123',
    );
    await tester.pumpAndSettle();
    await _ctrl(tester, LogicalKeyboardKey.keyC, shift: true);
    expect(copied, startsWith(s.calcTitle('quick')));
    expect(copied, contains('123'));

    await _ctrl(tester, LogicalKeyboardKey.keyL);
    expect(_firstField(tester).text, initial);
    await tester.pump(const Duration(seconds: 1));
  }, variant: _linux);
}
