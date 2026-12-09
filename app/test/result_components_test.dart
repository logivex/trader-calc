import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_calc_app/widgets/widgets.dart';
import 'package:trader_core/trader_core.dart';

Future<void> _pump(WidgetTester tester, Locale locale, Widget child) async {
  final theme = buildTheme(Brightness.dark, locale)
      .copyWith(platform: TargetPlatform.linux);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('fa')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: theme,
      home: Scaffold(
        body: Align(
          alignment: AlignmentDirectional.topStart,
          child: SizedBox(width: 360, child: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('split, true minus, unsigned zero, plain forms', () {
    expect(NumberParts.tryParse('-1,234.5%')!.display, '\u22121,234.5%');
    expect(NumberParts.tryParse('+0.35R')!.display, '+0.35R');
    expect(NumberParts.tryParse('-0.00')!.display, '0.00');
    expect(NumberParts.tryParse('+0.00')!.display, '0.00');
    for (final t in [
      'nan',
      '+inf%',
      'infx',
      '1e+06',
      '-',
      'Safe',
      '1 : 2.00'
    ]) {
      expect(NumberParts.tryParse(t), isNull, reason: t);
    }
    expect(plainDisplay('-'), '\u2013');
    expect(plainDisplay('-1e+06'), '\u22121e+06');
    expect(plainDisplay('-inf'), '-inf');
  });

  test('isolates wrap numeric arguments only', () {
    const s = S(Locale('fa'));
    expect(
        s.msg(const Msg('mc.dd_label', ['20'])), contains('\u2066-20%\u2069'));
    expect(
        s.msg(const Msg('page.enter', ['قیمت ورود'])), 'وارد کنید: قیمت ورود');
  });

  for (final locale in const [Locale('en'), Locale('fa')]) {
    final s = S(locale);
    final tag = locale.languageCode;

    testWidgets('exotic values render and points align ($tag)', (tester) async {
      final cells = [
        const Cell('1,234.5', Tone.neu),
        const Cell('7.25%', Tone.pos),
        const Cell('-0.00', Tone.neu),
        const Cell('nan', Tone.neu),
        const Cell('inf', Tone.neu),
        const Cell('1e+06', Tone.neu),
        const Cell('-', Tone.neu),
        Cell.fromMsg(const Msg('size.cell_safe'), Tone.pos),
      ];
      final values = [for (final c in cells) ResultValue.of(s, c)];
      await _pump(
        tester,
        locale,
        DecimalColumn(
          values: values,
          child: Column(
            children: [
              for (final v in values) ResultRow(label: 'L', value: v),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final t in ['nan', 'inf', '1e+06', '\u2013']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text(tag == 'fa' ? 'امن' : 'Safe'), findsOneWidget);
      final x = tester.getTopLeft(find.text('.5')).dx;
      expect(tester.getTopLeft(find.text('.25')).dx, closeTo(x, 0.01));
      expect(tester.getTopLeft(find.text('.00')).dx, closeTo(x, 0.01));
    });

    testWidgets('click copies the core text, underline 600 ms ($tag)',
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
      await _pump(
        tester,
        locale,
        Column(
          children: [
            const HeroFigure(label: 'H', value: ResultValue('-0.00', Tone.neu)),
            ResultRow(
              label: 'W',
              value: ResultValue.of(
                s,
                Cell.fromMsg(const Msg('comp.cell_never'), Tone.neu),
              ),
            ),
          ],
        ),
      );
      Color line() => ((tester
                  .widget<DecoratedBox>(
                      find.byKey(ResultRow.underlineKey).first)
                  .decoration as BoxDecoration)
              .border! as Border)
          .bottom
          .color;
      await tester.tap(find.text('0.00'));
      await tester.pump();
      expect(line().a, 1);
      await tester.pump(const Duration(milliseconds: 601));
      expect(line().a, 0);
      await tester.tap(find.text('W'));
      await tester.pump(const Duration(milliseconds: 601));
      expect(copied, ['-0.00', 'Never']);
    });

    testWidgets('empty hero, verdict and notice ($tag)', (tester) async {
      const result = CalcCells(
        [],
        {
          'verdict': ['x', 'neg'],
        },
        Msg('fib.outside'),
      );
      final notice = s.noticeText(const CalcRaised('ZeroDivisionError'));
      await _pump(
        tester,
        locale,
        Column(
          children: [
            Notice(text: notice),
            const HeroFigure(label: 'H', value: null),
            VerdictLine.of(s, result),
          ],
        ),
      );
      expect(find.text('\u2014'), findsOneWidget);
      expect(find.text(notice!), findsOneWidget);
      final verdict = tester.widget<Text>(find.text(s.verdictText(result)!));
      expect(verdict.style!.color, TraderColors.dark.neg);
      expect(
        s.noticeText(CalcMessage.fromMsg(const Msg('liq.lev'))),
        s.msg(const Msg('liq.lev')),
      );
    });
  }
}
