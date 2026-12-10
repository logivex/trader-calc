import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/l10n/calc_texts.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/shell/workspace.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/metrics.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_calc_app/widgets/widgets.dart';
import 'package:trader_core/trader_core.dart';

const _locales = [Locale('en'), Locale('fa')];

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

void _size(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Pumps one calculator screen on its own.
Future<void> _pumpScreen(
  WidgetTester tester,
  Locale locale,
  String id, {
  double width = 1280,
  VoidCallback? onBack,
}) async {
  _size(tester, width);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [localeProvider.overrideWith((ref) => locale)],
      child: _app(
        locale,
        Scaffold(
          body: CalculatorScreen(
            key: ValueKey('calc-$id'),
            id: id,
            onBack: onBack,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _field(String key) => find.descendant(
      of: find.byKey(CalculatorScreen.inputKey(key)),
      matching: find.byType(TextField),
    );

String _text(WidgetTester tester, String key) =>
    tester.widget<TextField>(_field(key)).controller!.text;

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_field(key), text);
  await tester.pump();
}

/// The Long example of golden/calculators.json (net +989.50).
Future<void> _fillPnl(WidgetTester tester) async {
  await _type(tester, 'margin', '1000');
  await _type(tester, 'lev', '10');
  await _type(tester, 'entry', '100');
  await _type(tester, 'exit', '110');
}

Finder _hero(String text) => find.descendant(
      of: find.byKey(CalculatorScreen.heroKey),
      matching: find.text(text),
    );

Finder _inRow(int output, String text) => find.descendant(
      of: find.byKey(CalculatorScreen.rowKey(output)),
      matching: find.text(text),
    );

Color? _color(WidgetTester tester, Finder f) =>
    tester.widget<Text>(f).style?.color;

TraderColors _colors(WidgetTester tester) =>
    tester.element(find.byType(CalculatorScreen)).colors;

String? _notice(WidgetTester tester) {
  final f = find.descendant(
    of: find.byKey(CalculatorScreen.noticeKey),
    matching: find.byType(Text),
  );
  return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(CalculatorScreen)));

void main() {
  for (final locale in _locales) {
    final tag = locale.languageCode;
    final s = S(locale);

    group('pnl screen ($tag)', () {
      testWidgets('starts with defaults, an Enter notice and dashes',
          (tester) async {
        await _pumpScreen(tester, locale, 'pnl');

        expect(find.text(s.calcTitle('pnl')), findsOneWidget);
        expect(find.text(s.calcSubtitle('pnl')), findsOneWidget);
        expect(_text(tester, 'fee'), '0.05'); // @fee from Settings
        expect(_text(tester, 'lev'), '1');
        expect(_text(tester, 'margin'), '');
        expect(find.text(s.calcText('choice.long')), findsOneWidget);
        expect(find.text(s.calcText('choice.short')), findsOneWidget);
        // Only the fee has the 'optional' placeholder (the text field keeps
        // it in the tree and shows it while the field is blank).
        expect(find.text(s.optionalHint), findsOneWidget);
        final missing = [
          for (final k in ['pnl.in.margin', 'pnl.in.entry', 'pnl.in.exit'])
            s.calcText(k),
        ].join(s.listSeparator);
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 0; i < 10; i++) {
          if (i == 5) continue;
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        // No Calculate button, no icons.
        expect(find.byType(Icon), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('live result: hero, rows, verdict, tones on the emphasis',
          (tester) async {
        await _pumpScreen(tester, locale, 'pnl');
        await _fillPnl(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_hero('+989.50'), findsOneWidget);
        expect(_color(tester, _hero('+989.50')), c.pos);
        expect(_hero(emptyDash), findsNothing);
        // Rows exclude the hero; the labels come from the spec.
        expect(find.text(s.calcText('pnl.out.net')), findsOneWidget);
        expect(find.byKey(CalculatorScreen.rowKey(5)), findsNothing);
        // Emphasis [3, 6]: Gross P&L and ROE use their tone...
        expect(_color(tester, _inRow(3, '+1,000')), c.pos);
        expect(_color(tester, _inRow(6, '+98')), c.pos);
        // ...the rest stay neutral, although the core tones them (Price move
        // pos, Fees warn, Break-even warn, Liquidation price neg).
        expect(_color(tester, _inRow(0, '+10')), c.text);
        expect(_color(tester, _inRow(4, '10')), c.text);
        expect(_color(tester, _inRow(7, '1,989')), c.text);
        expect(_color(tester, _inRow(8, '100')), c.text);
        expect(_color(tester, _inRow(9, '90')), c.text);
        final verdict = s.msg(const Msg('pnl.profit', ['989.50', '1,000.00']));
        expect(find.text(verdict), findsOneWidget);
        expect(_color(tester, find.text(verdict)), c.pos);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the side is a segmented choice; Short flips the result',
          (tester) async {
        await _pumpScreen(tester, locale, 'pnl');
        await _fillPnl(tester);

        await tester.tap(find.text(s.calcText('choice.short')));
        await tester.pump();
        await _type(tester, 'exit', '105');

        final c = _colors(tester);
        expect(_hero('${minusSign}510.25'), findsOneWidget);
        expect(_color(tester, _hero('${minusSign}510.25')), c.neg);
        expect(_color(tester, _inRow(6, '${minusSign}51')), c.neg);
        final loss = s.msg(const Msg('pnl.loss', ['510.25', '1,000.00']));
        expect(find.text(loss), findsOneWidget);
        expect(_color(tester, find.text(loss)), c.neg);

        // Past the liquidation price of the Short (109.5) the verdict says so.
        await _type(tester, 'exit', '110');
        final gone = s.msg(const Msg('pnl.beyond_liq'));
        expect(find.text(gone), findsOneWidget);
        expect(_color(tester, find.text(gone)), c.neg);
      });

      testWidgets('a field that stops parsing blanks the result',
          (tester) async {
        await _pumpScreen(tester, locale, 'pnl');
        await _fillPnl(tester);
        expect(_hero('+989.50'), findsOneWidget);

        // Typing: no error styling yet, the result is gone.
        await _type(tester, 'entry', 'abc');
        final invalid = s.msg(const Msg('page.invalid'));
        expect(find.text(invalid), findsNothing);
        expect(_hero('+989.50'), findsNothing);
        expect(_hero(emptyDash), findsOneWidget);
        expect(_inRow(3, emptyDash), findsOneWidget);
        expect(_notice(tester), isNull);

        // After blur: the page.invalid caption sits under the field.
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pump();
        expect(find.text(invalid), findsOneWidget);
        expect(_hero(emptyDash), findsOneWidget);
        expect(_notice(tester), isNull);

        // Fixing it brings the result back.
        await _type(tester, 'entry', '100');
        expect(find.text(invalid), findsNothing);
        expect(_hero('+989.50'), findsOneWidget);
      });

      testWidgets('blanking a required field shows the Enter notice again',
          (tester) async {
        await _pumpScreen(tester, locale, 'pnl');
        await _fillPnl(tester);
        await _type(tester, 'exit', '');

        final missing = s.calcText('pnl.in.exit');
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        expect(_hero('+989.50'), findsNothing);
      });

      testWidgets('core validation message is shown as the Notice',
          (tester) async {
        await _pumpScreen(tester, locale, 'pnl');
        await _fillPnl(tester);
        await _type(tester, 'lev', '0.5');

        expect(_notice(tester), s.msg(const Msg('pnl.invalid')));
        expect(_hero(emptyDash), findsOneWidget);
      });

      testWidgets('a raised core error shows page.raised', (tester) async {
        await _pumpScreen(tester, locale, 'pnl');
        await _fillPnl(tester);
        await _type(tester, 'fee', '100');

        expect(_notice(tester), s.msg(const Msg('page.raised')));
        expect(_hero(emptyDash), findsOneWidget);
      });

      testWidgets('Clear restores the defaults, including @fee',
          (tester) async {
        await _pumpScreen(tester, locale, 'pnl');
        await _fillPnl(tester);
        await _type(tester, 'fee', '0.3');
        await tester.tap(find.text(s.calcText('choice.short')));
        await tester.pump();

        await tester.tap(find.byKey(CalculatorScreen.clearKey));
        await tester.pump();

        expect(_text(tester, 'margin'), '');
        expect(_text(tester, 'lev'), '1');
        expect(_text(tester, 'entry'), '');
        expect(_text(tester, 'exit'), '');
        expect(_text(tester, 'fee'), '0.05');
        expect(_hero(emptyDash), findsOneWidget);
        // Side is Long again: filling the form gives the Long result.
        await _fillPnl(tester);
        expect(_hero('+989.50'), findsOneWidget);
      });

      testWidgets('a default changed in Settings retargets untouched inputs',
          (tester) async {
        await _pumpScreen(tester, locale, 'pnl');
        final settings = _container(tester).read(settingsProvider.notifier);

        settings.setDefault(CalcDefault.fee, '0.1');
        await tester.pumpAndSettle();
        expect(_text(tester, 'fee'), '0.1');

        // A value the user typed is theirs.
        await _type(tester, 'fee', '0.3');
        settings.setDefault(CalcDefault.fee, '0.2');
        await tester.pumpAndSettle();
        expect(_text(tester, 'fee'), '0.3');

        // Clear starts from the new default.
        await tester.tap(find.byKey(CalculatorScreen.clearKey));
        await tester.pump();
        expect(_text(tester, 'fee'), '0.2');
      });

      testWidgets('Copy results: title, inputs, --, results (Python copy)',
          (tester) async {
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
        await _pumpScreen(tester, locale, 'pnl');
        await _fillPnl(tester);

        await tester.tap(find.byKey(CalculatorScreen.copyKey));
        await tester.pump();

        String name(String k, [String unit = '']) =>
            unit.isEmpty ? s.calcText(k) : '${s.calcText(k)} ($unit)';
        expect(copied, [
          [
            s.calcTitle('pnl'),
            '${s.calcText('field.side')}: ${s.calcText('choice.long')}',
            '${name('pnl.in.margin')}: 1000',
            '${name('pnl.in.lev', 'x')}: 10',
            '${name('pnl.in.entry')}: 100',
            '${name('pnl.in.exit')}: 110',
            '${name('pnl.in.fee', '%')}: 0.05',
            '--',
            '${s.calcText('pnl.out.move')}: +10.00%',
            '${s.calcText('pnl.out.size')}: 100',
            '${s.calcText('pnl.out.value')}: 10,000.00',
            '${s.calcText('pnl.out.gross')}: +1,000.00',
            '${s.calcText('pnl.out.fees')}: 10.50',
            '${s.calcText('pnl.out.net')}: +989.50',
            '${s.calcText('pnl.out.roe')}: +98.95%',
            '${s.calcText('pnl.out.after')}: 1,989.50',
            '${s.calcText('pnl.out.be')}: 100.1001',
            '${s.calcText('pnl.out.liq')}: 90.5',
          ].join('\n'),
        ]);
        // The button says so for 600 ms, then goes back.
        expect(find.text(s.copiedLabel), findsOneWidget);
        expect(find.text(s.copyResults), findsNothing);
        await tester.pump(Metrics.copiedMark + const Duration(milliseconds: 1));
        expect(find.text(s.copiedLabel), findsNothing);
        expect(find.text(s.copyResults), findsOneWidget);
      });

      for (final width in [360.0, 840.0, 1280.0]) {
        testWidgets('$width: no overflow (empty and with a result)',
            (tester) async {
          await _pumpScreen(tester, locale, 'pnl', width: width);
          expect(tester.takeException(), isNull, reason: 'empty');
          await _fillPnl(tester);
          expect(tester.takeException(), isNull, reason: 'filled');
          await _type(tester, 'margin', '1,234,567');
          expect(tester.takeException(), isNull, reason: 'large margin');
          await _type(tester, 'exit', 'abc');
          FocusManager.instance.primaryFocus!.unfocus();
          await tester.pump();
          expect(tester.takeException(), isNull, reason: 'invalid exit');
        });
      }

      testWidgets(
          'panes: side by side from 640, stacked below, mirrored in RTL',
          (tester) async {
        final rtl = locale.languageCode == 'fa';
        await _pumpScreen(tester, locale, 'pnl', width: 1280);
        var input =
            tester.getTopLeft(find.byKey(CalculatorScreen.inputKey('margin')));
        var hero = tester.getTopLeft(find.byKey(CalculatorScreen.heroKey));
        if (rtl) {
          expect(input.dx, greaterThan(hero.dx));
        } else {
          expect(input.dx, lessThan(hero.dx));
        }
        final inputs =
            tester.getSize(find.byKey(CalculatorScreen.inputKey('margin')));
        expect(inputs.width, closeTo(320, 0.01));

        await _pumpScreen(tester, locale, 'pnl', width: 360);
        input =
            tester.getTopLeft(find.byKey(CalculatorScreen.inputKey('margin')));
        hero = tester.getTopLeft(find.byKey(CalculatorScreen.heroKey));
        expect(input.dy, lessThan(hero.dy));
        expect(input.dx, closeTo(hero.dx, 0.01));
      });
    });

    group('quick screen ($tag)', () {
      testWidgets('hero is Profit / Loss, only Return is emphasised',
          (tester) async {
        await _pumpScreen(tester, locale, 'quick');

        expect(find.text(s.calcTitle('quick')), findsOneWidget);
        expect(find.text(s.calcSubtitle('quick')), findsOneWidget);
        expect(_hero(emptyDash), findsOneWidget);
        expect(find.text(s.calcText('quick.out.profit')), findsOneWidget);
        expect(
          _notice(tester),
          s.msg(Msg('page.enter', [s.calcText('quick.in.inv')])),
        );

        await _type(tester, 'inv', '1000');
        expect(_notice(tester), s.msg(const Msg('quick.need_input')));

        await _type(tester, 'pct', '-5');
        final c = _colors(tester);
        expect(_notice(tester), isNull);
        expect(_hero('${minusSign}50.00'), findsOneWidget);
        expect(_color(tester, _hero('${minusSign}50.00')), c.neg);
        expect(find.byKey(CalculatorScreen.rowKey(0)), findsNothing);
        expect(_color(tester, _inRow(1, '${minusSign}5')), c.neg);
        expect(_color(tester, _inRow(2, '950')), c.text);
      });

      testWidgets('the current value works instead of the percent',
          (tester) async {
        await _pumpScreen(tester, locale, 'quick');
        await _type(tester, 'inv', '1k');
        await _type(tester, 'cur', '1,250');

        expect(_hero('+250.00'), findsOneWidget);
        expect(_inRow(1, '+25'), findsOneWidget);
        expect(_inRow(2, '1,250'), findsOneWidget);
      });

      testWidgets('zero invested amount is the core message', (tester) async {
        await _pumpScreen(tester, locale, 'quick');
        await _type(tester, 'inv', '0');
        await _type(tester, 'pct', '5');

        expect(_notice(tester), s.msg(const Msg('quick.inv_zero')));
        expect(_hero(emptyDash), findsOneWidget);
      });
    });
  }

  group('opened from the index', () {
    Future<void> pumpApp(WidgetTester tester, Locale locale, double w) async {
      _size(tester, w);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [localeProvider.overrideWith((ref) => locale)],
          child: const TraderCalcApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
        '1280: first calculator is the quick screen; inputs are kept '
        'when switching calculators', (tester) async {
      await pumpApp(tester, const Locale('en'), 1280);
      expect(find.byType(CalculatorScreen), findsOneWidget);
      expect(find.byType(CalculatorPlaceholder), findsNothing);

      await _type(tester, 'inv', '500');
      await tester.tap(find.byKey(const ValueKey('index-row-pnl')));
      await tester.pumpAndSettle();
      expect(find.byType(CalculatorScreen), findsOneWidget);
      expect(find.text('+989.50'), findsNothing);
      expect(_text(tester, 'fee'), '0.05');

      await _type(tester, 'margin', '2000');
      await tester.tap(find.byKey(const ValueKey('index-row-quick')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'inv'), '500');
      await tester.tap(find.byKey(const ValueKey('index-row-pnl')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'margin'), '2000');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a calculator without a screen yet keeps the placeholder',
        (tester) async {
      await pumpApp(tester, const Locale('en'), 1280);
      await tester.tap(find.byKey(const ValueKey('index-row-size')));
      await tester.pumpAndSettle();
      expect(find.byType(CalculatorScreen), findsNothing);
      expect(find.byType(CalculatorPlaceholder), findsOneWidget);
    });

    for (final locale in _locales) {
      testWidgets('360 (${locale.languageCode}): index, calculator, back',
          (tester) async {
        final s = S(locale);
        await pumpApp(tester, locale, 360);

        await tester.tap(find.byKey(const ValueKey('index-row-pnl')));
        await tester.pumpAndSettle();
        expect(find.byType(CalculatorScreen), findsOneWidget);
        expect(find.text(s.calcTitle('pnl')), findsOneWidget);
        expect(find.byKey(BackToIndexLink.backKey), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(BackToIndexLink.backKey));
        await tester.pumpAndSettle();
        expect(find.byType(CalculatorScreen), findsNothing);
        expect(find.text(s.calcTitle('pnl')), findsOneWidget);
      });
    }
  });
}
