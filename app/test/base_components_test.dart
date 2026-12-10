import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/metrics.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_calc_app/widgets/focus_ring.dart';
import 'package:trader_calc_app/widgets/widgets.dart';

const _locales = [Locale('en'), Locale('fa')];

Future<void> _pump(
  WidgetTester tester,
  Locale locale,
  Widget child, {
  double width = 360,
  Brightness brightness = Brightness.dark,
  TargetPlatform platform = TargetPlatform.linux,
}) async {
  tester.view.physicalSize = Size(width, 600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final theme = buildTheme(brightness, locale).copyWith(platform: platform);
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
      darkTheme: theme,
      home: Scaffold(
        body: Align(alignment: AlignmentDirectional.topStart, child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

TraderColors _colors(WidgetTester tester, Type widget) =>
    tester.element(find.byType(widget).first).colors;

BoxDecoration _deco(WidgetTester tester, Key key) =>
    tester.widget<AnimatedContainer>(find.byKey(key)).decoration!
        as BoxDecoration;

Color _ringColor(WidgetTester tester) {
  final d = tester
      .widget<DecoratedBox>(find.byKey(FocusRing.ringKey))
      .decoration as BoxDecoration;
  return (d.border! as Border).top.color;
}

void main() {
  for (final locale in _locales) {
    final fa = locale.languageCode == 'fa';
    final tag = locale.languageCode;

    group('TraderTextButton ($tag)', () {
      final label = fa ? 'پاک کردن' : 'Clear';

      testWidgets('tap calls onPressed', (tester) async {
        var n = 0;
        await _pump(tester, locale,
            TraderTextButton(label: label, onPressed: () => n++));
        await tester.tap(find.text(label));
        expect(n, 1);
      });

      testWidgets('Enter and Space activate it when focused', (tester) async {
        var n = 0;
        await _pump(
          tester,
          locale,
          TraderTextButton(label: label, autofocus: true, onPressed: () => n++),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(n, 1);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        expect(n, 2);
      });

      testWidgets('focus shows the accent ring, no focus no ring',
          (tester) async {
        await _pump(
            tester, locale, TraderTextButton(label: label, onPressed: () {}));
        expect(find.byKey(FocusRing.ringKey), findsNothing);

        await _pump(
          tester,
          locale,
          TraderTextButton(label: label, autofocus: true, onPressed: () {}),
        );
        expect(find.byKey(FocusRing.ringKey), findsOneWidget);
        expect(_ringColor(tester), _colors(tester, TraderTextButton).accent);
      });

      testWidgets('hover fills with surfaceHigh', (tester) async {
        await _pump(
            tester, locale, TraderTextButton(label: label, onPressed: () {}));
        final c = _colors(tester, TraderTextButton);
        expect(_deco(tester, TraderTextButton.surfaceKey).color!.a, 0);

        final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await g.addPointer(location: Offset.zero);
        addTearDown(g.removePointer);
        await g.moveTo(tester.getCenter(find.byType(TraderTextButton)));
        await tester.pumpAndSettle();
        expect(_deco(tester, TraderTextButton.surfaceKey).color, c.surfaceHigh);
      });

      testWidgets('outline, radius 2 and filled variant use tokens',
          (tester) async {
        await _pump(
            tester, locale, TraderTextButton(label: label, onPressed: () {}));
        final c = _colors(tester, TraderTextButton);
        final plain = _deco(tester, TraderTextButton.surfaceKey);
        expect((plain.border! as Border).top.color, c.outline);
        expect(plain.borderRadius, BorderRadius.circular(Radii.sm));

        await _pump(tester, locale,
            TraderTextButton(label: label, filled: true, onPressed: () {}));
        final filled = _deco(tester, TraderTextButton.surfaceKey);
        expect(filled.color, c.accent);
        expect(tester.widget<Text>(find.text(label)).style!.color, c.onAccent);
      });

      testWidgets('row height 28 on pointer, 40 on touch', (tester) async {
        final b = TraderTextButton(label: label, onPressed: () {});
        await _pump(tester, locale, b);
        expect(tester.getSize(find.byKey(TraderTextButton.surfaceKey)).height,
            Metrics.rowPointer);
        await _pump(tester, locale, b, platform: TargetPlatform.android);
        expect(tester.getSize(find.byKey(TraderTextButton.surfaceKey)).height,
            Metrics.rowTouch);
      });

      testWidgets('buttons in a row mirror in RTL', (tester) async {
        await _pump(
          tester,
          locale,
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TraderTextButton(label: 'A', onPressed: () {}),
              TraderTextButton(label: 'B', onPressed: () {}),
            ],
          ),
        );
        final a = tester.getCenter(find.text('A')).dx;
        final b = tester.getCenter(find.text('B')).dx;
        expect(a < b, !fa);
      });
    });

    group('SegmentedChoice ($tag)', () {
      final long = fa ? 'لانگ' : 'Long';
      final short = fa ? 'شورت' : 'Short';
      Widget build(ValueChanged<String> onChanged,
              {bool autofocus = false, String value = 'long'}) =>
          SegmentedChoice<String>(
            autofocus: autofocus,
            value: value,
            onChanged: onChanged,
            options: [
              SegmentOption(value: 'long', label: long),
              SegmentOption(value: 'short', label: short),
            ],
          );

      testWidgets('selected is accent with underline, others textDim',
          (tester) async {
        await _pump(tester, locale, build((_) {}));
        final c = _colors(tester, SegmentedChoice<String>);
        expect(tester.widget<Text>(find.text(long)).style!.color, c.accent);
        expect(tester.widget<Text>(find.text(short)).style!.color, c.textDim);
        Color underline(int i) => ((tester
                    .widget<DecoratedBox>(
                        find.byKey(SegmentedChoice.underlineKey(i)))
                    .decoration as BoxDecoration)
                .border! as Border)
            .bottom
            .color;
        expect(underline(0), c.accent);
        expect(underline(1).a, 0);
        expect(find.text('/'), findsOneWidget);
      });

      testWidgets('tap selects', (tester) async {
        final got = <String>[];
        await _pump(tester, locale, build(got.add));
        await tester.tap(find.text(short));
        expect(got, ['short']);
      });

      testWidgets('arrows move, Enter and Space select', (tester) async {
        final got = <String>[];
        await _pump(tester, locale, build(got.add, autofocus: true));
        final forward =
            fa ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight;
        await tester.sendKeyEvent(forward);
        await tester.pump();
        expect(got, isEmpty);
        expect(find.byKey(FocusRing.ringKey), findsOneWidget);
        expect(
          tester.getCenter(find.byKey(FocusRing.ringKey)).dx,
          closeTo(
              tester.getCenter(find.byKey(SegmentedChoice.underlineKey(1))).dx,
              1),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(got, ['short']);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        expect(got, ['short', 'long']);
      });

      testWidgets('left/right follow the visual order', (tester) async {
        final got = <String>[];
        await _pump(tester, locale, build(got.add, autofocus: true));
        // The key that points away from the second option stays on the first.
        final back =
            fa ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft;
        await tester.sendKeyEvent(back);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(got, ['long']);
      });

      testWidgets('options mirror in RTL', (tester) async {
        await _pump(tester, locale, build((_) {}));
        final l = tester.getCenter(find.text(long)).dx;
        final s = tester.getCenter(find.text(short)).dx;
        expect(l < s, !fa);
      });

      testWidgets('wraps to a second line instead of overflowing',
          (tester) async {
        final names = fa
            ? ['کلاسیک', 'فیبوناچی', 'کاماریلا', 'وودی']
            : ['Classic', 'Fibonacci', 'Camarilla', 'Woodie'];
        final got = <String>[];
        await _pump(
          tester,
          locale,
          SizedBox(
            width: 200,
            child: SegmentedChoice<String>(
              value: names.first,
              onChanged: got.add,
              options: [
                for (final n in names) SegmentOption(value: n, label: n),
              ],
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final box = tester.getRect(find.byType(SegmentedChoice<String>));
        expect(box.width, lessThanOrEqualTo(200));
        // More than one line: the last option sits below the first.
        expect(
          tester.getCenter(find.text(names.last)).dy,
          greaterThan(tester.getCenter(find.text(names.first)).dy),
        );
        // Every option stays inside the box and can be tapped.
        for (final n in names) {
          final r = tester.getRect(find.text(n));
          expect(r.left, greaterThanOrEqualTo(box.left - 0.01), reason: n);
          expect(r.right, lessThanOrEqualTo(box.right + 0.01), reason: n);
          await tester.tap(find.text(n));
        }
        expect(got, names);
      });
    });

    group('NumberField ($tag)', () {
      final label = fa ? 'قیمت ورود' : 'Entry price';
      final invalidText = fa ? 'عدد معتبر وارد کنید' : 'Enter a valid number';
      final optional = fa ? 'اختیاری' : 'optional';
      final field = find.byType(TextField);

      testWidgets('never rewrites typed text and echoes the parsed value',
          (tester) async {
        final ctrl = TextEditingController();
        await _pump(
            tester,
            locale,
            SizedBox(
                width: 360,
                child: NumberField(label: label, controller: ctrl)));
        await tester.enterText(field, '10k');
        await tester.pump();
        expect(ctrl.text, '10k');
        expect(find.text('= 10,000'), findsOneWidget);

        await tester.enterText(field, '  1,000k ');
        await tester.pump();
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pump();
        expect(ctrl.text, '  1,000k ');
        expect(find.text('= 1,000,000'), findsOneWidget);
      });

      testWidgets('echo for Persian digits, percent and exponent',
          (tester) async {
        await _pump(tester, locale,
            SizedBox(width: 360, child: NumberField(label: label)));
        await tester.enterText(field, '۱۲۳');
        await tester.pump();
        expect(find.text('= 123'), findsOneWidget);
        await tester.enterText(field, '5%');
        await tester.pump();
        expect(find.text('= 5'), findsOneWidget);
        await tester.enterText(field, '1e3');
        await tester.pump();
        expect(find.text('= 1,000'), findsOneWidget);
      });

      testWidgets('no echo for plain numbers', (tester) async {
        await _pump(tester, locale,
            SizedBox(width: 360, child: NumberField(label: label)));
        for (final t in ['1000', '-2.5', '.5', '5.']) {
          await tester.enterText(field, t);
          await tester.pump();
          expect(find.textContaining('='), findsNothing, reason: t);
        }
      });

      testWidgets('invalid only after Enter, cleared by typing',
          (tester) async {
        final ctrl = TextEditingController();
        await _pump(
          tester,
          locale,
          SizedBox(
            width: 360,
            child: NumberField(
                label: label,
                controller: ctrl,
                isLast: true,
                invalidText: invalidText),
          ),
        );
        final c = _colors(tester, NumberField);
        await tester.enterText(field, 'abc');
        await tester.pump();
        expect(find.text(invalidText), findsNothing);

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(find.text(invalidText), findsOneWidget);
        expect(
          (_deco(tester, NumberField.rowKey).border! as Border).bottom.color,
          c.warn,
        );
        expect(ctrl.text, 'abc');

        await tester.enterText(field, 'abcd');
        await tester.pump();
        expect(find.text(invalidText), findsNothing);
      });

      testWidgets('invalid after blur', (tester) async {
        await _pump(
          tester,
          locale,
          SizedBox(
            width: 360,
            child: Column(children: [
              NumberField(label: label, invalidText: invalidText),
              NumberField(label: 'B'),
            ]),
          ),
        );
        await tester.enterText(field.first, '1..2');
        await tester.pump();
        expect(find.text(invalidText), findsNothing);
        await tester.tap(field.last);
        await tester.pump();
        expect(find.text(invalidText), findsOneWidget);
      });

      testWidgets('Esc restores the value it had on focus', (tester) async {
        final ctrl = TextEditingController(text: '5');
        final seen = <String>[];
        await _pump(
          tester,
          locale,
          SizedBox(
            width: 360,
            child: NumberField(
                label: label, controller: ctrl, onChanged: seen.add),
          ),
        );
        await tester.tap(field);
        await tester.enterText(field, '99');
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(ctrl.text, '5');
        expect(seen.last, '5');
      });

      testWidgets('focus selects all, fill is surfaceHigh, line is accent',
          (tester) async {
        final ctrl = TextEditingController(text: '1234');
        await _pump(
          tester,
          locale,
          SizedBox(
              width: 360,
              child:
                  NumberField(label: label, controller: ctrl, autofocus: true)),
        );
        final c = _colors(tester, NumberField);
        expect(ctrl.selection,
            const TextSelection(baseOffset: 0, extentOffset: 4));
        final d = _deco(tester, NumberField.rowKey);
        expect(d.color, c.surfaceHigh);
        expect((d.border! as Border).bottom.color, c.accent);
      });

      testWidgets('a click selects all', (tester) async {
        final ctrl = TextEditingController(text: '1234');
        await _pump(
            tester,
            locale,
            SizedBox(
                width: 360,
                child: NumberField(label: label, controller: ctrl)));
        await tester.tap(field);
        await tester.pump();
        expect(ctrl.selection,
            const TextSelection(baseOffset: 0, extentOffset: 4));
      });

      testWidgets('Enter goes to the next field; on the last it stays',
          (tester) async {
        final a = TextEditingController();
        final b = TextEditingController();
        await _pump(
          tester,
          locale,
          SizedBox(
            width: 360,
            child: Column(children: [
              NumberField(label: 'A', controller: a),
              NumberField(label: 'B', controller: b, isLast: true),
            ]),
          ),
        );
        await tester.showKeyboard(field.first);
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pump();
        expect(
            tester.widget<TextField>(field.last).focusNode!.hasFocus, isTrue);

        await tester.enterText(field.last, '12');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(
            tester.widget<TextField>(field.last).focusNode!.hasFocus, isTrue);
        expect(
            b.selection, const TextSelection(baseOffset: 0, extentOffset: 2));
      });

      testWidgets('hover tints the row; placeholder shows while empty',
          (tester) async {
        await _pump(
          tester,
          locale,
          SizedBox(
              width: 360,
              child: NumberField(label: label, placeholder: optional)),
        );
        expect(find.text(optional), findsOneWidget);
        final c = _colors(tester, NumberField);
        final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await g.addPointer(location: Offset.zero);
        addTearDown(g.removePointer);
        await g.moveTo(tester.getCenter(find.text(label)));
        await tester.pumpAndSettle();
        expect(_deco(tester, NumberField.rowKey).color, c.hoverTint);
      });

      testWidgets('label sits at inline-start, value at inline-end',
          (tester) async {
        await _pump(tester, locale,
            SizedBox(width: 360, child: NumberField(label: label, unit: '%')));
        final l = tester.getCenter(find.text(label)).dx;
        final v = tester.getCenter(field).dx;
        expect(l < v, !fa);
      });

      testWidgets('long label and echo do not overflow at 320 px',
          (tester) async {
        final ctrl = TextEditingController(text: '12.5k');
        await _pump(
          tester,
          locale,
          SizedBox(
            width: 320,
            child: NumberField(
              label: fa
                  ? 'حداکثر مقدار ریسک قابل قبول برای هر معامله در حساب'
                  : 'Maximum acceptable risk amount per trade on the account',
              controller: ctrl,
              unit: '%',
            ),
          ),
          width: 320,
        );
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('light theme uses the light tokens', (tester) async {
    await _pump(
      tester,
      const Locale('en'),
      SizedBox(
          width: 360,
          child: NumberField(label: 'Entry price', autofocus: true)),
      brightness: Brightness.light,
    );
    final c = _colors(tester, NumberField);
    expect(c.accent, TraderColors.light.accent);
    expect(_deco(tester, NumberField.rowKey).color,
        TraderColors.light.surfaceHigh);
  });

  testWidgets('touch density gives a 40 px number row', (tester) async {
    await _pump(
      tester,
      const Locale('en'),
      SizedBox(width: 360, child: NumberField(label: 'Entry price')),
      platform: TargetPlatform.android,
    );
    expect(tester.getSize(find.byKey(NumberField.rowKey)).height,
        Metrics.rowTouch);
  });
}
