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

/// The caption of the hero figure (the same words as the title on the size
/// screen, so a plain `find.text` finds two).
Finder _heroLabel(String text) => find.descendant(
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

/// The Long example of golden/calculators.json (stop is hit before
/// liquidation: Position size 19.6078).
Future<void> _fillSize(WidgetTester tester) async {
  await _type(tester, 'bal', '10000');
  await _type(tester, 'entry', '100');
  await _type(tester, 'sl', '95');
}

/// Long 100 / 95 / 110 with a 40% win rate and a risk amount of 100.
Future<void> _fillRr(WidgetTester tester) async {
  await _type(tester, 'entry', '100');
  await _type(tester, 'sl', '95');
  await _type(tester, 'tp', '110');
  await _type(tester, 'wr', '40');
  await _type(tester, 'risk', '100');
}

/// Long 10 units at 100, stop 95, half out at 105 and half at 110.
Future<void> _fillScale(WidgetTester tester) async {
  await _type(tester, 'entry', '100');
  await _type(tester, 'sl', '95');
  await _type(tester, 'qty', '10');
  await _type(tester, 't1', '105');
  await _type(tester, 'c1', '50');
  await _type(tester, 't2', '110');
  await _type(tester, 'c2', '50');
}

/// Long: 10 at 100 and 20 at 90 (average 93.3333, no current price).
Future<void> _fillDca(WidgetTester tester) async {
  await _type(tester, 'p1', '100');
  await _type(tester, 'q1', '10');
  await _type(tester, 'p2', '90');
  await _type(tester, 'q2', '20');
}

/// Long at 100 with the default 10x and 0.5% (liquidation 90.5).
Future<void> _fillLiq(WidgetTester tester) => _type(tester, 'entry', '100');

/// Long 10,000 with the default 0.01% every 8 h for 7 days (pays 21.00).
Future<void> _fillFund(WidgetTester tester) =>
    _type(tester, 'notional', '10000');

/// 1,000 at 10% for 12 periods (3,138.43).
Future<void> _fillComp(WidgetTester tester) async {
  await _type(tester, 'start', '1000');
  await _type(tester, 'g', '10');
  await _type(tester, 'n', '12');
}

/// Peak 10,000, now 8,000: a 20% drawdown.
Future<void> _fillDd(WidgetTester tester) async {
  await _type(tester, 'peak', '10000');
  await _type(tester, 'cur', '8000');
}

final Map<String, Future<void> Function(WidgetTester)> _fills = {
  'size': _fillSize,
  'rr': _fillRr,
  'scale': _fillScale,
  'dca': _fillDca,
  'liq': _fillLiq,
  'fund': _fillFund,
  'comp': _fillComp,
  'dd': _fillDd,
};

/// A field of each screen that gets a bad number in the overflow test.
const Map<String, String> _badField = {
  'size': 'entry',
  'rr': 'entry',
  'scale': 'entry',
  'dca': 'p1',
  'liq': 'entry',
  'fund': 'notional',
  'comp': 'start',
  'dd': 'peak',
};

Rect _rect(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(CalculatorScreen.inputKey(key)));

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

    group('size screen ($tag)', () {
      testWidgets('starts with the Settings defaults, an Enter notice, dashes',
          (tester) async {
        await _pumpScreen(tester, locale, 'size');

        // The title and the hero label (Position size) read the same.
        expect(find.text(s.calcTitle('size')), findsNWidgets(2));
        expect(find.text(s.calcSubtitle('size')), findsOneWidget);
        expect(_text(tester, 'risk'), '1'); // @risk
        expect(_text(tester, 'lev'), '10'); // @lev
        expect(_text(tester, 'fee'), '0.05'); // @fee
        expect(_text(tester, 'bal'), '');
        // Only the fee says 'optional'.
        expect(find.text(s.optionalHint), findsOneWidget);
        final missing = [
          for (final k in ['size.in.bal', 'size.in.entry', 'size.in.sl'])
            s.calcText(k),
        ].join(s.listSeparator);
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 0; i < 10; i++) {
          if (i == 2) continue;
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('valid: hero, rows, Liquidation check and verdict in tone',
          (tester) async {
        await _pumpScreen(tester, locale, 'size');
        await _fillSize(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_heroLabel(s.calcText('size.out.size')), findsOneWidget);
        expect(_hero('19.6078'), findsOneWidget);
        expect(_color(tester, _hero('19.6078')), c.accent);
        expect(find.byKey(CalculatorScreen.rowKey(2)), findsNothing);
        // Emphasis [5, 8]: Margin % of balance is neutral here, the word
        // cell Safe is pos.
        expect(_color(tester, _inRow(5, '2')), c.text);
        final safe = s.msg(const Msg('size.cell_safe'));
        expect(_color(tester, _inRow(8, safe)), c.pos);
        // The core tones these cells, the screen does not: Risk amount warn,
        // Liquidation price neg, Target at 2R pos.
        expect(_color(tester, _inRow(0, '100')), c.text);
        expect(_color(tester, _inRow(7, '90')), c.text);
        expect(_color(tester, _inRow(9, '110')), c.text);
        final verdict = s.msg(const Msg('size.stop_first'));
        expect(find.text(verdict), findsOneWidget);
        expect(_color(tester, find.text(verdict)), c.pos);
        expect(tester.takeException(), isNull);
      });

      testWidgets('liquidation before the stop, and margin over 100%',
          (tester) async {
        await _pumpScreen(tester, locale, 'size');
        await _fillSize(tester);
        await _type(tester, 'lev', '100');
        final c = _colors(tester);

        final first = s.msg(const Msg('size.cell_liq_first'));
        expect(_color(tester, _inRow(8, first)), c.neg);
        expect(_color(tester, _inRow(5, '0')), c.text);
        final verdict = s.msg(const Msg('size.liq_first'));
        expect(_color(tester, find.text(verdict)), c.neg);

        await _type(tester, 'bal', '1000');
        await _type(tester, 'risk', '5');
        await _type(tester, 'sl', '99');
        await _type(tester, 'lev', '1');
        await _type(tester, 'fee', '');
        expect(_hero('50'), findsOneWidget);
        expect(_color(tester, _inRow(5, '500')), c.neg);
        final over = s.msg(const Msg('size.margin_over', ['500']));
        expect(_color(tester, find.text(over)), c.warn);
      });

      testWidgets('blanking a required field shows the Enter notice again',
          (tester) async {
        await _pumpScreen(tester, locale, 'size');
        await _fillSize(tester);
        await _type(tester, 'sl', '');

        final missing = s.calcText('size.in.sl');
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        expect(_hero('19.6078'), findsNothing);
      });

      testWidgets('validation: the stop on the wrong side, then leverage',
          (tester) async {
        await _pumpScreen(tester, locale, 'size');
        await _fillSize(tester);
        await _type(tester, 'sl', '105');

        expect(_notice(tester), s.msg(const Msg('size.stop_side')));
        expect(_hero(emptyDash), findsOneWidget);

        // The same stop is right for a Short.
        await tester.tap(find.text(s.calcText('choice.short')));
        await tester.pump();
        expect(_notice(tester), isNull);
        expect(_hero('19.6078'), findsOneWidget);
        expect(_color(tester, _inRow(7, '109')), _colors(tester).text);

        await _type(tester, 'lev', '0.5');
        expect(_notice(tester), s.msg(const Msg('size.invalid')));
        expect(_hero(emptyDash), findsOneWidget);
      });
    });

    group('rr screen ($tag)', () {
      testWidgets('starts blank: Enter notice and dashes', (tester) async {
        await _pumpScreen(tester, locale, 'rr');

        expect(find.text(s.calcTitle('rr')), findsOneWidget);
        expect(find.text(s.calcSubtitle('rr')), findsOneWidget);
        // Win rate and Risk amount are optional.
        expect(find.text(s.optionalHint), findsNWidgets(2));
        final missing = [
          for (final k in ['rr.in.entry', 'rr.in.sl', 'rr.in.tp'])
            s.calcText(k),
        ].join(s.listSeparator);
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 1; i < 6; i++) {
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('valid: hero, Expectancy in tone, verdict', (tester) async {
        await _pumpScreen(tester, locale, 'rr');
        await _fillRr(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_heroLabel(s.calcText('rr.out.rr')), findsOneWidget);
        expect(_hero('1 : 2.00'), findsOneWidget);
        expect(find.byKey(CalculatorScreen.rowKey(0)), findsNothing);
        // Emphasis [4]: Expectancy is pos at a 40% win rate.
        expect(_color(tester, _inRow(4, '+0')), c.pos);
        // Risk neg, Reward pos, Break-even warn, Potential gain pos in the
        // core; neutral on screen.
        expect(_color(tester, _inRow(1, '${minusSign}5')), c.text);
        expect(_color(tester, _inRow(2, '+10')), c.text);
        expect(_color(tester, _inRow(3, '33')), c.text);
        expect(_color(tester, _inRow(5, '200')), c.text);
        final verdict = s.msg(const Msg('rr.good', ['33']));
        expect(_color(tester, find.text(verdict)), c.pos);

        // A 20% win rate turns the expectancy negative.
        await _type(tester, 'wr', '20');
        expect(_color(tester, _inRow(4, '${minusSign}0')), c.neg);
        // Blank optional inputs: not applicable cells.
        await _type(tester, 'wr', '');
        await _type(tester, 'risk', '');
        expect(_inRow(4, notApplicableDash), findsOneWidget);
        expect(_inRow(5, notApplicableDash), findsOneWidget);
        expect(_color(tester, _inRow(4, notApplicableDash)), c.textDim);
        expect(tester.takeException(), isNull);
      });

      testWidgets('blanking a required field shows the Enter notice again',
          (tester) async {
        await _pumpScreen(tester, locale, 'rr');
        await _fillRr(tester);
        await _type(tester, 'tp', '');

        final missing = s.calcText('rr.in.tp');
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
      });

      testWidgets('validation: target on the wrong side, then a weak ratio',
          (tester) async {
        await _pumpScreen(tester, locale, 'rr');
        await _fillRr(tester);
        await _type(tester, 'tp', '90');

        expect(_notice(tester), s.msg(const Msg('rr.order')));
        expect(_hero(emptyDash), findsOneWidget);

        await _type(tester, 'tp', '107');
        await _type(tester, 'wr', '');
        await _type(tester, 'risk', '');
        expect(_notice(tester), isNull);
        expect(_hero('1 : 1.40'), findsOneWidget);
        final verdict = s.msg(const Msg('rr.lt2', ['42']));
        expect(_color(tester, find.text(verdict)), _colors(tester).warn);
      });
    });

    group('scale screen ($tag)', () {
      testWidgets('starts with the fee default, blank targets, Enter notice',
          (tester) async {
        await _pumpScreen(tester, locale, 'scale');

        expect(find.text(s.calcTitle('scale')), findsOneWidget);
        expect(find.text(s.calcSubtitle('scale')), findsOneWidget);
        expect(_text(tester, 'fee'), '0.05');
        for (final i in [1, 2, 3, 4]) {
          expect(_text(tester, 't$i'), '');
          expect(_text(tester, 'c$i'), '');
          expect(find.text(s.calcText('scale.in.t$i')), findsOneWidget);
          expect(find.text(s.calcText('scale.in.c$i')), findsOneWidget);
        }
        // Only the fee says 'optional'; the target rows can be left blank.
        expect(find.text(s.optionalHint), findsOneWidget);
        final missing = [
          for (final k in ['scale.in.entry', 'scale.in.sl', 'scale.in.qty'])
            s.calcText(k),
        ].join(s.listSeparator);
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 0; i < 8; i++) {
          if (i == 5) continue;
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('the target and close % rows form groups', (tester) async {
        await _pumpScreen(tester, locale, 'scale');

        // One gap (Gap.md) above each target row, none between the target
        // and its close %.
        expect(_rect(tester, 't1').top - _rect(tester, 'fee').bottom,
            closeTo(Gap.md, 0.01));
        for (final i in [1, 2, 3, 4]) {
          expect(_rect(tester, 'c$i').top,
              closeTo(_rect(tester, 't$i').bottom, 0.01),
              reason: 'close % $i is under target $i');
          if (i > 1) {
            expect(_rect(tester, 't$i').top - _rect(tester, 'c${i - 1}').bottom,
                closeTo(Gap.md, 0.01),
                reason: 'gap above target $i');
          }
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('valid: hero, Blended R in tone, verdict', (tester) async {
        await _pumpScreen(tester, locale, 'scale');
        await _fillScale(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_heroLabel(s.calcText('scale.out.net')), findsOneWidget);
        expect(_hero('+73.96'), findsOneWidget);
        expect(_color(tester, _hero('+73.96')), c.pos);
        expect(find.byKey(CalculatorScreen.rowKey(5)), findsNothing);
        // Emphasis [6]: Blended R.
        expect(_color(tester, _inRow(6, '+1')), c.pos);
        // Gross profit is pos and Risk at stop / Fees warn in the core.
        expect(_color(tester, _inRow(3, '+75')), c.text);
        expect(_color(tester, _inRow(0, '50')), c.text);
        expect(_color(tester, _inRow(4, '1')), c.text);
        expect(_inRow(1, '107'), findsOneWidget);
        expect(_inRow(2, '100'), findsOneWidget);
        expect(_inRow(7, '0'), findsOneWidget);
        final verdict = s.msg(const Msg('scale.weak', ['1.48']));
        expect(_color(tester, find.text(verdict)), c.warn);
        expect(tester.takeException(), isNull);
      });

      testWidgets('blanking a required field shows the Enter notice again',
          (tester) async {
        await _pumpScreen(tester, locale, 'scale');
        await _fillScale(tester);
        await _type(tester, 'qty', '');

        final missing = s.calcText('scale.in.qty');
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
      });

      testWidgets('validation: no target, half a target, over 100%',
          (tester) async {
        await _pumpScreen(tester, locale, 'scale');
        await _type(tester, 'entry', '100');
        await _type(tester, 'sl', '95');
        await _type(tester, 'qty', '10');
        expect(_notice(tester), s.msg(const Msg('scale.none')));
        expect(_hero(emptyDash), findsOneWidget);

        await _type(tester, 't1', '105');
        expect(
            _notice(tester), s.msg(const Msg('scale.target_invalid', ['1'])));

        await _type(tester, 'c1', '60');
        await _type(tester, 't2', '110');
        await _type(tester, 'c2', '60');
        expect(_notice(tester), s.msg(const Msg('scale.over100', ['120'])));
        expect(_hero(emptyDash), findsOneWidget);

        await _type(tester, 'c2', '40');
        expect(_notice(tester), isNull);
        expect(_hero(emptyDash), findsNothing);

        // A target on the wrong side of the entry.
        await _type(tester, 't2', '90');
        expect(_notice(tester), s.msg(const Msg('scale.target_above', ['2'])));
      });

      testWidgets('Clear restores the fee default and empties every row',
          (tester) async {
        await _pumpScreen(tester, locale, 'scale');
        await _fillScale(tester);
        await _type(tester, 'fee', '0.3');
        await tester.tap(find.byKey(CalculatorScreen.clearKey));
        await tester.pump();

        for (final k in ['entry', 'sl', 'qty', 't1', 'c1', 't2', 'c2']) {
          expect(_text(tester, k), '', reason: k);
        }
        expect(_text(tester, 'fee'), '0.05');
        expect(_hero(emptyDash), findsOneWidget);
      });

      testWidgets('Copy results names the repeated rows like Python',
          (tester) async {
        final copied = _captureClipboard(tester);
        await _pumpScreen(tester, locale, 'scale');
        await _fillScale(tester);

        await tester.tap(find.byKey(CalculatorScreen.copyKey));
        await tester.pump();

        String name(String k, [String unit = '']) =>
            unit.isEmpty ? s.calcText(k) : '${s.calcText(k)} ($unit)';
        expect(copied, [
          [
            s.calcTitle('scale'),
            '${s.calcText('field.side')}: ${s.calcText('choice.long')}',
            '${name('scale.in.entry')}: 100',
            '${name('scale.in.sl')}: 95',
            '${name('scale.in.qty')}: 10',
            '${name('scale.in.fee', '%')}: 0.05',
            '${name('scale.in.t1')}: 105',
            '${name('scale.in.c1', '%')}: 50',
            '${name('scale.in.t2')}: 110',
            '${name('scale.in.c2', '%')}: 50',
            '--',
            '${s.calcText('scale.out.risk')}: 50.00',
            '${s.calcText('scale.out.avg')}: 107.5',
            '${s.calcText('scale.out.closed')}: 100.0%',
            '${s.calcText('scale.out.gross')}: +75.00',
            '${s.calcText('scale.out.fees')}: 1.04',
            '${s.calcText('scale.out.net')}: +73.96',
            '${s.calcText('scale.out.br')}: +1.48R',
            '${s.calcText('scale.out.left')}: 0',
          ].join('\n'),
        ]);
        await tester.pump(Metrics.copiedMark + const Duration(milliseconds: 1));
      });
    });

    group('dca screen ($tag)', () {
      testWidgets('nothing entered: the core asks for an entry, dashes',
          (tester) async {
        await _pumpScreen(tester, locale, 'dca');

        expect(find.text(s.calcTitle('dca')), findsOneWidget);
        expect(find.text(s.calcSubtitle('dca')), findsOneWidget);
        for (final i in [1, 2, 3, 4, 5]) {
          expect(_text(tester, 'p$i'), '');
          expect(_text(tester, 'q$i'), '');
          expect(find.text(s.calcText('dca.in.p$i')), findsOneWidget);
          expect(find.text(s.calcText('dca.in.q$i')), findsOneWidget);
        }
        // Nothing is required, so there is no Enter notice; only the
        // current price says 'optional'.
        expect(find.text(s.optionalHint), findsOneWidget);
        expect(_notice(tester), s.msg(const Msg('dca.none')));
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 1; i < 6; i++) {
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('the price and quantity rows form groups', (tester) async {
        await _pumpScreen(tester, locale, 'dca');

        expect(_rect(tester, 'p1').top - _rect(tester, 'side').bottom,
            closeTo(Gap.md, 0.01));
        for (final i in [1, 2, 3, 4, 5]) {
          expect(_rect(tester, 'q$i').top,
              closeTo(_rect(tester, 'p$i').bottom, 0.01),
              reason: 'quantity $i is under price $i');
          if (i > 1) {
            expect(_rect(tester, 'p$i').top - _rect(tester, 'q${i - 1}').bottom,
                closeTo(Gap.md, 0.01),
                reason: 'gap above price $i');
          }
        }
        expect(_rect(tester, 'cur').top - _rect(tester, 'q5').bottom,
            closeTo(Gap.md, 0.01));
        expect(tester.takeException(), isNull);
      });

      testWidgets('valid: average entry; P&L stays a dash until a price',
          (tester) async {
        await _pumpScreen(tester, locale, 'dca');
        await _fillDca(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_heroLabel(s.calcText('dca.out.avg')), findsOneWidget);
        expect(_hero('93.3333'), findsOneWidget);
        expect(_color(tester, _hero('93.3333')), c.accent);
        expect(_inRow(1, '30'), findsOneWidget);
        expect(_inRow(2, '2,800'), findsOneWidget);
        for (final i in [3, 4, 5]) {
          expect(_inRow(i, notApplicableDash), findsOneWidget,
              reason: 'row $i');
          expect(_color(tester, _inRow(i, notApplicableDash)), c.textDim);
        }

        // Emphasis [4, 5]: Unrealized P&L and P&L % follow the tone.
        await _type(tester, 'cur', '110');
        expect(_inRow(3, '3,300'), findsOneWidget);
        expect(_color(tester, _inRow(4, '+500')), c.pos);
        expect(_color(tester, _inRow(5, '+17')), c.pos);
        await _type(tester, 'cur', '80');
        expect(_color(tester, _inRow(4, '${minusSign}400')), c.neg);
        expect(_color(tester, _inRow(5, '${minusSign}14')), c.neg);
        // The same price is a gain for a Short.
        await tester.tap(find.text(s.calcText('choice.short')));
        await tester.pump();
        expect(_color(tester, _inRow(4, '+400')), c.pos);
        expect(_color(tester, _inRow(5, '+14')), c.pos);
        // No verdict line for this calculator.
        expect(tester.takeException(), isNull);
      });

      testWidgets('validation: a price without a quantity', (tester) async {
        await _pumpScreen(tester, locale, 'dca');
        await _fillDca(tester);
        await _type(tester, 'p3', '50');

        expect(_notice(tester), s.msg(const Msg('dca.entry_invalid', ['3'])));
        expect(_hero(emptyDash), findsOneWidget);

        await _type(tester, 'q3', '10');
        expect(_notice(tester), isNull);
        expect(_hero(emptyDash), findsNothing);

        // A text that is not a number blanks the result, caption after blur.
        await _type(tester, 'q4', 'abc');
        expect(_hero(emptyDash), findsOneWidget);
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pump();
        expect(find.text(s.msg(const Msg('page.invalid'))), findsOneWidget);
      });

      testWidgets('Copy results names the repeated rows like Python',
          (tester) async {
        final copied = _captureClipboard(tester);
        await _pumpScreen(tester, locale, 'dca');
        await _fillDca(tester);
        await _type(tester, 'cur', '110');

        await tester.tap(find.byKey(CalculatorScreen.copyKey));
        await tester.pump();

        expect(copied, [
          [
            s.calcTitle('dca'),
            '${s.calcText('field.side')}: ${s.calcText('choice.long')}',
            '${s.calcText('dca.in.p1')}: 100',
            '${s.calcText('dca.in.q1')}: 10',
            '${s.calcText('dca.in.p2')}: 90',
            '${s.calcText('dca.in.q2')}: 20',
            '${s.calcText('dca.in.cur')}: 110',
            '--',
            '${s.calcText('dca.out.avg')}: 93.3333',
            '${s.calcText('dca.out.qty')}: 30',
            '${s.calcText('dca.out.cost')}: 2,800.00',
            '${s.calcText('dca.out.value')}: 3,300.00',
            '${s.calcText('dca.out.pnl')}: +500.00',
            '${s.calcText('dca.out.pct')}: +17.86%',
          ].join('\n'),
        ]);
        await tester.pump(Metrics.copiedMark + const Duration(milliseconds: 1));
      });
    });

    group('liq screen ($tag)', () {
      testWidgets('starts with @lev and @mmr, an Enter notice and dashes',
          (tester) async {
        await _pumpScreen(tester, locale, 'liq');

        // The title and the hero label (Liquidation price) read the same.
        expect(find.text(s.calcTitle('liq')), findsNWidgets(2));
        expect(find.text(s.calcSubtitle('liq')), findsOneWidget);
        expect(_text(tester, 'lev'), '10');
        expect(_text(tester, 'mmr'), '0.5');
        expect(find.text(s.optionalHint), findsOneWidget);
        final missing = s.calcText('liq.in.entry');
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 1; i < 4; i++) {
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('valid: hero, neutral rows, verdict from 20x',
          (tester) async {
        await _pumpScreen(tester, locale, 'liq');
        await _fillLiq(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_hero('90.5'), findsOneWidget);
        expect(_color(tester, _hero('90.5')), c.neg);
        final cell = s.msg(const Msg('liq.cell_of_margin', ['10.00']));
        expect(_color(tester, _inRow(1, '${minusSign}9')), c.text);
        expect(_color(tester, _inRow(2, '10')), c.text);
        expect(_color(tester, _inRow(3, cell)), c.text);
        final adverse = s.msg(const Msg('liq.adverse', ['4.50']));
        expect(find.text(adverse), findsNothing);

        await _type(tester, 'lev', '20');
        expect(_color(tester, find.text(adverse)), c.warn);
        await _type(tester, 'lev', '50');
        final wipe = s.msg(const Msg('liq.wipe', ['50', '1.50']));
        expect(_color(tester, find.text(wipe)), c.neg);

        await tester.tap(find.text(s.calcText('choice.short')));
        await tester.pump();
        await _type(tester, 'lev', '10');
        expect(_hero('109.5'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('validation order; a blank margin rate uses Settings',
          (tester) async {
        await _pumpScreen(tester, locale, 'liq');
        await _fillLiq(tester);
        await _type(tester, 'mmr', '10');
        expect(_notice(tester), s.msg(const Msg('liq.mmr')));
        expect(_hero(emptyDash), findsOneWidget);
        await _type(tester, 'lev', '0.5');
        expect(_notice(tester), s.msg(const Msg('liq.lev')));
        await _type(tester, 'entry', '0');
        expect(_notice(tester), s.msg(const Msg('liq.entry')));

        await _type(tester, 'entry', '100');
        await _type(tester, 'lev', '10');
        await _type(tester, 'mmr', '');
        expect(_notice(tester), isNull);
        expect(_hero('90.5'), findsOneWidget);
      });

      testWidgets('Settings retarget the margin rate; Clear restores it',
          (tester) async {
        await _pumpScreen(tester, locale, 'liq');
        await _fillLiq(tester);
        _container(tester)
            .read(settingsProvider.notifier)
            .setDefault(CalcDefault.mmr, '1');
        await tester.pumpAndSettle();
        expect(_text(tester, 'mmr'), '1');
        expect(_hero('91'), findsOneWidget);

        await tester.tap(find.byKey(CalculatorScreen.clearKey));
        await tester.pump();
        expect(_text(tester, 'entry'), '');
        expect(_text(tester, 'lev'), '10');
        expect(_text(tester, 'mmr'), '1');
        expect(_hero(emptyDash), findsOneWidget);
      });

      testWidgets('Copy results keeps the core text of the word cell',
          (tester) async {
        final copied = _captureClipboard(tester);
        await _pumpScreen(tester, locale, 'liq');
        await _fillLiq(tester);

        await tester.tap(find.byKey(CalculatorScreen.copyKey));
        await tester.pump();

        expect(copied, [
          [
            s.calcTitle('liq'),
            '${s.calcText('field.side')}: ${s.calcText('choice.long')}',
            '${s.calcText('liq.in.entry')}: 100',
            '${s.calcText('liq.in.lev')} (x): 10',
            '${s.calcText('liq.in.mmr')} (%): 0.5',
            '--',
            '${s.calcText('liq.out.price')}: 90.5',
            '${s.calcText('liq.out.dist')}: -9.50%',
            '${s.calcText('liq.out.im')}: 10.00%',
            '${s.calcText('liq.out.loss')}: 10.00% of margin',
          ].join('\n'),
        ]);
        await tester.pump(Metrics.copiedMark + const Duration(milliseconds: 1));
      });
    });

    group('fund screen ($tag)', () {
      testWidgets('starts with the literal defaults and an Enter notice',
          (tester) async {
        await _pumpScreen(tester, locale, 'fund');

        expect(find.text(s.calcTitle('fund')), findsOneWidget);
        expect(find.text(s.calcSubtitle('fund')), findsOneWidget);
        expect(_text(tester, 'rate'), '0.01');
        expect(_text(tester, 'hours'), '8');
        expect(_text(tester, 'days'), '7');
        expect(find.text(s.optionalHint), findsOneWidget);
        final missing = s.calcText('fund.in.notional');
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        for (final i in [0, 1, 3, 4, 5, 6]) {
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('paying, receiving and a zero rate', (tester) async {
        await _pumpScreen(tester, locale, 'fund');
        await _fillFund(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_heroLabel(s.calcText('fund.out.total')), findsOneWidget);
        expect(_hero('${minusSign}21.00'), findsOneWidget);
        expect(_color(tester, _hero('${minusSign}21.00')), c.neg);
        expect(_inRow(5, notApplicableDash), findsOneWidget);
        // Emphasis [5] only.
        await _type(tester, 'margin', '1000');
        expect(_color(tester, _inRow(5, '${minusSign}2')), c.neg);
        expect(_color(tester, _inRow(1, '${minusSign}1')), c.text);
        expect(_color(tester, _inRow(3, '${minusSign}10')), c.text);
        expect(_color(tester, _inRow(4, '${minusSign}0')), c.text);
        expect(_color(tester, _inRow(6, '0')), c.text);
        final cost = s.msg(const Msg('fund.cost', ['21.00', '0.210']));
        expect(_color(tester, find.text(cost)), c.warn);

        await tester.tap(find.text(s.calcText('choice.short')));
        await tester.pump();
        expect(_color(tester, _hero('+21.00')), c.pos);
        expect(_color(tester, _inRow(5, '+2')), c.pos);
        expect(_inRow(6, notApplicableDash), findsOneWidget);
        final pays = s.msg(const Msg('fund.pays', ['21.00']));
        expect(_color(tester, find.text(pays)), c.pos);

        // Zero has no sign and no tone, and there is no verdict.
        await _type(tester, 'rate', '0');
        expect(_color(tester, _hero('0.00')), c.accent);
        expect(find.text(pays), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('blank required input, then the core validation',
          (tester) async {
        await _pumpScreen(tester, locale, 'fund');
        await _fillFund(tester);
        await _type(tester, 'hours', '');
        final missing = s.calcText('fund.in.hours');
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);

        await _type(tester, 'hours', '8');
        await _type(tester, 'days', '0');
        expect(_notice(tester), s.msg(const Msg('fund.invalid')));
        expect(_hero(emptyDash), findsOneWidget);
      });

      testWidgets('Copy results skips the not applicable margin cell',
          (tester) async {
        final copied = _captureClipboard(tester);
        await _pumpScreen(tester, locale, 'fund');
        await _fillFund(tester);

        await tester.tap(find.byKey(CalculatorScreen.copyKey));
        await tester.pump();

        expect(copied, [
          [
            s.calcTitle('fund'),
            '${s.calcText('field.side')}: ${s.calcText('choice.long')}',
            '${s.calcText('fund.in.notional')}: 10000',
            '${s.calcText('fund.in.rate')} (%): 0.01',
            '${s.calcText('fund.in.hours')}: 8',
            '${s.calcText('fund.in.days')}: 7',
            '--',
            '${s.calcText('fund.out.n')}: 21.0',
            '${s.calcText('fund.out.per')}: -1.00',
            '${s.calcText('fund.out.total')}: -21.00',
            '${s.calcText('fund.out.apr')}: -10.95%',
            '${s.calcText('fund.out.pv')}: -0.21%',
            '${s.calcText('fund.out.cover')}: 0.210%',
          ].join('\n'),
        ]);
        await tester.pump(Metrics.copiedMark + const Duration(milliseconds: 1));
      });
    });

    group('comp screen ($tag)', () {
      testWidgets('starts blank: Enter notice and dashes', (tester) async {
        await _pumpScreen(tester, locale, 'comp');

        expect(find.text(s.calcTitle('comp')), findsOneWidget);
        expect(find.text(s.calcSubtitle('comp')), findsOneWidget);
        expect(find.text(s.optionalHint), findsNWidgets(2));
        final missing = [
          for (final k in ['comp.in.start', 'comp.in.g', 'comp.in.n'])
            s.calcText(k),
        ].join(s.listSeparator);
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);
        for (var i = 1; i < 7; i++) {
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('valid: profit rows in tone, periods to target and Never',
          (tester) async {
        await _pumpScreen(tester, locale, 'comp');
        await _fillComp(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_color(tester, _hero('3,138.43')), c.pos);
        expect(_color(tester, _inRow(1, '+2,138')), c.pos);
        expect(_color(tester, _inRow(2, '+213')), c.pos);
        expect(_color(tester, _inRow(3, '3')), c.text);
        expect(_inRow(4, notApplicableDash), findsOneWidget);
        expect(_color(tester, _inRow(5, '+285')), c.text);
        expect(_color(tester, _inRow(6, '7')), c.text);

        await _type(tester, 'target', '2000');
        expect(_color(tester, _inRow(4, '8')), c.text);

        await _type(tester, 'g', '-5');
        expect(_color(tester, _hero('540.36')), c.neg);
        expect(_color(tester, _inRow(1, '${minusSign}459')), c.neg);
        expect(_color(tester, _inRow(2, '${minusSign}45')), c.neg);
        final never = s.msg(const Msg('comp.cell_never'));
        expect(_color(tester, _inRow(4, never)), c.text);
        expect(_inRow(6, notApplicableDash), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('blank required input, then the core validation',
          (tester) async {
        await _pumpScreen(tester, locale, 'comp');
        await _fillComp(tester);
        await _type(tester, 'n', '');
        final missing = s.calcText('comp.in.n');
        expect(_notice(tester), s.msg(Msg('page.enter', [missing])));
        expect(_hero(emptyDash), findsOneWidget);

        await _type(tester, 'n', '0');
        expect(_notice(tester), s.msg(const Msg('comp.periods')));
        await _type(tester, 'g', '-100');
        expect(_notice(tester), s.msg(const Msg('comp.gain')));
        await _type(tester, 'start', '0');
        expect(_notice(tester), s.msg(const Msg('comp.start')));
        expect(_hero(emptyDash), findsOneWidget);
      });
    });

    group('dd screen ($tag)', () {
      testWidgets('nothing entered: the core asks for input, dashes',
          (tester) async {
        await _pumpScreen(tester, locale, 'dd');

        expect(find.text(s.calcTitle('dd')), findsOneWidget);
        expect(find.text(s.calcSubtitle('dd')), findsOneWidget);
        expect(find.text(s.optionalHint), findsNothing);
        expect(_notice(tester), s.msg(const Msg('dd.need_input')));
        expect(_hero(emptyDash), findsOneWidget);
        for (final i in [0, 2, 3]) {
          expect(_inRow(i, emptyDash), findsOneWidget, reason: 'row $i');
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('balances, then the percent wins; verdict by depth',
          (tester) async {
        await _pumpScreen(tester, locale, 'dd');
        await _fillDd(tester);
        final c = _colors(tester);

        expect(_notice(tester), isNull);
        expect(_color(tester, _hero('+25.00%')), c.pos);
        expect(_color(tester, _inRow(0, '${minusSign}20')), c.text);
        expect(_color(tester, _inRow(2, '2,000')), c.text);
        expect(_color(tester, _inRow(3, '1')), c.text);
        final mid = s.msg(const Msg('dd.mid', ['25.0']));
        expect(_color(tester, find.text(mid)), c.warn);

        await _type(tester, 'dd', '5');
        expect(_hero('+5.26%'), findsOneWidget);
        final small = s.msg(const Msg('dd.small', ['5.0', '5.3']));
        expect(_color(tester, find.text(small)), c.pos);

        await _type(tester, 'dd', '50');
        await _type(tester, 'peak', '');
        expect(_inRow(2, notApplicableDash), findsOneWidget);
        final deep = s.msg(const Msg('dd.deep', ['100']));
        expect(_color(tester, find.text(deep)), c.neg);
        expect(tester.takeException(), isNull);
      });

      testWidgets('core messages and a raised division by zero',
          (tester) async {
        await _pumpScreen(tester, locale, 'dd');
        await _type(tester, 'dd', '100');
        expect(_notice(tester), s.msg(const Msg('dd.total')));
        expect(_hero(emptyDash), findsOneWidget);

        await _type(tester, 'dd', '');
        await _type(tester, 'peak', '100');
        await _type(tester, 'cur', '120');
        expect(_notice(tester), s.msg(const Msg('dd.none')));

        await _type(tester, 'peak', '0');
        expect(_notice(tester), s.msg(const Msg('page.raised')));
        expect(_hero(emptyDash), findsOneWidget);
      });
    });

    group('new screens: no overflow ($tag)', () {
      for (final id in _fills.keys) {
        for (final width in [360.0, 840.0, 1280.0]) {
          testWidgets('$id $width: empty, with a result, with a bad number',
              (tester) async {
            await _pumpScreen(tester, locale, id, width: width);
            expect(tester.takeException(), isNull, reason: 'empty');
            await _fills[id]!(tester);
            expect(tester.takeException(), isNull, reason: 'filled');
            await _type(tester, _badField[id]!, 'abc');
            FocusManager.instance.primaryFocus!.unfocus();
            await tester.pump();
            expect(tester.takeException(), isNull, reason: 'invalid number');
          });
        }
      }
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
      await tester.tap(find.byKey(const ValueKey('index-row-kelly')));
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
