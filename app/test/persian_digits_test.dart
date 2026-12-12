import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';
import 'package:trader_calc_app/l10n/persian_digits.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/widgets/widgets.dart';
import 'package:trader_core/trader_core.dart';

const _th = persianThousands;
const _dec = persianDecimal;
const _pct = persianPercent;
const _lri = '\u2066';
const _pdi = '\u2069';

ThemeData _theme(Locale locale) => buildTheme(Brightness.dark, locale)
    .copyWith(platform: TargetPlatform.linux);

Widget _app(Locale locale, Widget home) => MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('fa')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _theme(locale),
      darkTheme: _theme(locale),
      home: home,
    );

/// [child] drawn the way the app draws it, with [persian] digits on or off.
Future<void> _pumpWidget(
  WidgetTester tester,
  Widget child, {
  required bool persian,
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(
    _app(
      locale,
      Scaffold(
        body: DigitStyle(
          persian: persian,
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(width: 360, child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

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
  group('persianNumber', () {
    test('maps digits, comma, point and percent', () {
      expect(persianNumber('0123456789'), '۰۱۲۳۴۵۶۷۸۹');
      expect(persianNumber('1,234.50%'), '۱${_th}۲۳۴${_dec}۵۰$_pct');
      expect(persianNumber('-12.5'), '-۱۲${_dec}۵');
    });

    test('keeps everything else', () {
      expect(persianNumber('2.5R'), '۲${_dec}۵R');
      expect(persianNumber('x'), 'x');
      expect(persianNumber('abc 1'), 'abc ۱');
      expect(persianNumber(''), '');
      expect(persianNumber('\u2212+'), '\u2212+');
    });
  });

  group('persianText', () {
    test('maps digits and the separators between digits', () {
      expect(
        persianText('Need 40% wins, 1,000 trades.'),
        'Need ۴۰$_pct wins, ۱${_th}۰۰۰ trades.',
      );
      expect(persianText('ratio 1.5.'), 'ratio ۱${_dec}۵.');
      expect(persianText('1e+06'), '۱e+۰۶');
    });

    test('leaves punctuation and a lone percent sign alone', () {
      expect(persianText('Liq. before stop!'), 'Liq. before stop!');
      expect(persianText('a, b. c'), 'a, b. c');
      expect(persianText('50 %'), '۵۰ %');
      expect(persianText('%'), '%');
      expect(persianText('Never'), 'Never');
    });

    test('looks through the isolates around a number', () {
      expect(
        persianText('$_lri-12.5%$_pdi'),
        '$_lri-۱۲${_dec}۵$_pct$_pdi',
      );
      expect(persianText('$_lri' '12$_pdi%'), '$_lri' '۱۲$_pdi$_pct');
      expect(
        persianText('$_lri' '12$_pdi.$_lri' '5$_pdi'),
        '$_lri' '۱۲$_pdi$_dec$_lri' '۵$_pdi',
      );
    });

    test('Persian digits already there count as digits', () {
      expect(persianText('۱۲%'), '۱۲$_pct');
      expect(persianText('۱.۵'), '۱${_dec}۵');
    });
  });

  group('NumberParts.persian', () {
    test('maps the parts and keeps the sign and the suffix letters', () {
      final p = NumberParts.tryParse('-1,234.5%')!.persian();
      expect(p.sign, minusSign);
      expect(p.integer, '۱${_th}۲۳۴');
      expect(p.fraction, '${_dec}۵');
      expect(p.suffix, _pct);
      expect(p.display, '$minusSign۱${_th}۲۳۴${_dec}۵$_pct');
      expect(NumberParts.tryParse('+0.35R')!.persian().display, '+۰${_dec}۳۵R');
      expect(NumberParts.tryParse('12')!.persian().display, '۱۲');
    });

    test('zero keeps having no sign', () {
      expect(NumberParts.tryParse('-0.00')!.persian().display, '۰${_dec}۰۰');
    });
  });

  group('results', () {
    testWidgets('rows draw Persian parts and the points still line up',
        (tester) async {
      const cells = ['-1,234.5', '7.25%', 'nan', '1e+06', '12'];
      final values = [
        for (final c in cells) ResultValue(c, Tone.neu),
      ];
      await _pumpWidget(
        tester,
        DecimalColumn(
          values: values,
          child: Column(
            children: [
              for (final v in values) ResultRow(label: 'L', value: v),
            ],
          ),
        ),
        persian: true,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('$minusSign۱${_th}۲۳۴'), findsOneWidget);
      expect(find.text('${_dec}۵'), findsOneWidget);
      expect(find.text('۷'), findsOneWidget);
      expect(find.text('${_dec}۲۵'), findsOneWidget);
      expect(find.text(_pct), findsOneWidget);
      expect(find.text('۱۲'), findsOneWidget);
      expect(find.text('nan'), findsOneWidget);
      expect(find.text('۱e+۰۶'), findsOneWidget);
      for (final western in ['1,234', '7', '.25', '%', '12', '1e+06']) {
        expect(find.text(western), findsNothing, reason: western);
      }
      final x = tester.getTopLeft(find.text('${_dec}۵')).dx;
      expect(tester.getTopLeft(find.text('${_dec}۲۵')).dx, closeTo(x, 0.01));
    });

    testWidgets('digits stay Western when the setting is off', (tester) async {
      await _pumpWidget(
        tester,
        const Column(
          children: [
            HeroFigure(label: 'H', value: ResultValue('12.5%', Tone.pos)),
            ResultRow(label: 'R', value: ResultValue('-1,234.5', Tone.neu)),
            VerdictLine(text: 'Need 40% wins.'),
          ],
        ),
        persian: false,
      );
      expect(find.text('12.5%'), findsOneWidget);
      expect(find.text('$minusSign' '1,234'), findsOneWidget);
      expect(find.text('Need 40% wins.'), findsOneWidget);
    });

    testWidgets('hero, labels, word cells and the verdict', (tester) async {
      await _pumpWidget(
        tester,
        const Column(
          children: [
            HeroFigure(label: 'H 5%', value: ResultValue('+989.50', Tone.pos)),
            HeroFigure(label: 'P', value: ResultValue('12.5%', Tone.pos)),
            ResultRow(
              label: 'Trades - 3W 2L',
              value: ResultValue('x', Tone.neu, words: '~ 1,200 trades'),
            ),
            VerdictLine(text: 'Need 40% wins, 1,000 trades.'),
          ],
        ),
        persian: true,
      );
      expect(find.text('+۹۸۹${_dec}۵۰'), findsOneWidget);
      expect(find.text('۱۲${_dec}۵$_pct'), findsOneWidget);
      expect(find.text('H ۵$_pct'), findsOneWidget);
      expect(find.text('Trades - ۳W ۲L'), findsOneWidget);
      expect(find.text('~ ۱${_th}۲۰۰ trades'), findsOneWidget);
      expect(
        find.text('Need ۴۰$_pct wins, ۱${_th}۰۰۰ trades.'),
        findsOneWidget,
      );
    });

    testWidgets('click copies the Western core text', (tester) async {
      final copied = _captureClipboard(tester);
      await _pumpWidget(
        tester,
        const Column(
          children: [
            HeroFigure(label: 'H', value: ResultValue('-1,234.50%', Tone.neg)),
            ResultRow(label: 'R', value: ResultValue('+7.25', Tone.pos)),
          ],
        ),
        persian: true,
      );
      await tester.tap(find.text('$minusSign۱${_th}۲۳۴${_dec}۵۰$_pct'));
      await tester.pump(const Duration(milliseconds: 601));
      await tester.tap(find.text('+۷'));
      await tester.pump(const Duration(milliseconds: 601));
      expect(copied, ['-1,234.50%', '+7.25']);
    });

    testWidgets('a persian-language screen with Persian digits lays out',
        (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await _pumpWidget(
        tester,
        const Column(
          children: [
            HeroFigure(
              label: 'H',
              value: ResultValue('-1,234,567,890.12345678', Tone.neg),
            ),
            ResultRow(
              label: 'A very long label that has to wrap onto a second line',
              value: ResultValue('1,234,567.12345678%', Tone.neu),
            ),
          ],
        ),
        persian: true,
        locale: const Locale('fa'),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('in the app', () {
    testWidgets('the app tells every screen which digits to use',
        (tester) async {
      Future<bool> persianWith(Map<String, String> stored) async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              keyValueStoreProvider
                  .overrideWithValue(MemoryKeyValueStore(stored)),
            ],
            child: const TraderCalcApp(),
          ),
        );
        await tester.pumpAndSettle();
        return DigitStyle.persianOf(
          tester.element(find.byType(Scaffold).first),
        );
      }

      expect(await persianWith({}), isFalse);
      expect(await persianWith({'persian_digits': 'true'}), isTrue);
      expect(await persianWith({'persian_digits': 'yes'}), isFalse);
    });

    for (final locale in const [Locale('en'), Locale('fa')]) {
      testWidgets(
          'a calculator shows Persian digits, keeps the input and copies '
          'Western (${locale.languageCode})', (tester) async {
        final copied = _captureClipboard(tester);
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              keyValueStoreProvider.overrideWithValue(
                MemoryKeyValueStore({'persian_digits': 'true'}),
              ),
              localeProvider.overrideWith((ref) => locale),
            ],
            child: Consumer(
              builder: (context, ref, _) => _app(
                locale,
                Scaffold(
                  body: DigitStyle(
                    persian: ref.watch(persianDigitsProvider),
                    child: const CalculatorScreen(id: 'pnl'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> type(String key, String text) async {
          await tester.enterText(
            find.descendant(
              of: find.byKey(CalculatorScreen.inputKey(key)),
              matching: find.byType(TextField),
            ),
            text,
          );
          await tester.pump();
        }

        await type('margin', '1,000');
        await type('lev', '10');
        await type('entry', '100');
        await type('exit', '110');

        // golden/calculators.json: net +989.50, gross +1,000.
        Finder inHero(String text) => find.descendant(
              of: find.byKey(CalculatorScreen.heroKey),
              matching: find.text(text),
            );
        expect(inHero('+۹۸۹${_dec}۵۰'), findsOneWidget);
        expect(inHero('+989.50'), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(CalculatorScreen.rowKey(3)),
            matching: find.text('+۱${_th}۰۰۰'),
          ),
          findsOneWidget,
        );

        // Inputs show exactly what was typed.
        final field = tester.widget<TextField>(
          find.descendant(
            of: find.byKey(CalculatorScreen.inputKey('margin')),
            matching: find.byType(TextField),
          ),
        );
        expect(field.controller!.text, '1,000');

        await tester.tap(inHero('+۹۸۹${_dec}۵۰'));
        await tester.pump(const Duration(milliseconds: 601));
        expect(copied, ['+989.50']);
      });
    }
  });
}
