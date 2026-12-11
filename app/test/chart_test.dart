import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/l10n/calc_texts.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/widgets/widgets.dart';

const _locales = [Locale('en'), Locale('fa')];

/// Plot area 300 x 154 with the default margins.
const _size = Size(390, 200);

ChartScale _scale(double min, double max, int count) =>
    ChartScale(size: _size, min: min, max: max, count: count);

Widget _app(Locale locale, Widget home) {
  final theme = buildTheme(Brightness.dark, locale)
      .copyWith(platform: TargetPlatform.linux);
  return MaterialApp(
    locale: locale,
    supportedLocales: _locales,
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: theme,
    darkTheme: theme,
    home: Scaffold(body: home),
  );
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Locale locale, {
  String id = 'comp',
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [localeProvider.overrideWith((ref) => locale)],
      child: _app(locale, CalculatorScreen(id: id)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(CalculatorScreen.inputKey(key)),
      matching: find.byType(TextField),
    ),
    text,
  );
  await tester.pump();
}

/// 1,000 growing 10% for 12 periods: 3,138.43 at the end.
Future<void> _fill(WidgetTester tester) async {
  await _type(tester, 'start', '1000');
  await _type(tester, 'g', '10');
  await _type(tester, 'n', '12');
}

Finder get _plot => find.byKey(ChartFrame.plotKey);
Finder get _readout => find.byKey(ChartFrame.readoutKey);

String _readoutText(WidgetTester tester) => tester.widget<Text>(_readout).data!;

void main() {
  // Expected numbers come from the Python `Plot`, `ax` and `hover_chart`.
  group('scaling (Python Plot)', () {
    test('6% pad, x spread over the plot, y upwards', () {
      final s = _scale(100, 200, 3);
      expect(s.lo, closeTo(94, 1e-9));
      expect(s.hi, closeTo(206, 1e-9));
      expect(s.x(0), 70);
      expect(s.x(1), 220);
      expect(s.x(2), 370);
      expect(s.y(100), closeTo(163.75, 1e-9));
      expect(s.y(200), closeTo(26.25, 1e-9));
      expect(s.gridY(0), 18);
      expect(s.gridY(3), 172);
      expect(s.tickLabels(), ['206', '168.6667', '131.3333', '94']);
    });

    test('a flat series gets a range of its own', () {
      final s = _scale(500, 500, 3);
      expect(s.lo, closeTo(498.88, 1e-9));
      expect(s.hi, closeTo(501.12, 1e-9));
      expect(s.y(500), closeTo(95, 1e-9));
      expect(s.tickLabels(), ['501.12', '500.3733', '499.6267', '498.88']);
    });

    test('tick labels are core fmtAxis with a true minus', () {
      expect(
        _scale(-200000, 1000, 2).tickLabels(),
        ['13.1K', '\u221262K', '\u2212137K', '\u2212212K'],
      );
      expect(chartNumber('-0'), '0');
      expect(chartNumber('-1,234.50'), '\u22121,234.50');
    });

    test('count is at least 2; a huge flat value does not give NaN', () {
      expect(_scale(1, 2, 1).count, 2);
      final s = _scale(1e300, 1e300, 2);
      expect(s.y(1e300).isFinite, isTrue);
    });

    test('too small a canvas does not fit (Python ok)', () {
      ChartScale at(double w, double h) =>
          ChartScale(size: Size(w, h), min: 0, max: 1, count: 2);
      expect(at(390, 200).fits, isTrue);
      expect(at(140, 200).fits, isFalse);
      expect(at(390, 90).fits, isFalse);
    });

    test('nearest point; the first one wins a tie', () {
      final s = _scale(1000, 3138.43, 13);
      expect(s.nearest(0, 13), 0);
      expect(s.nearest(s.x(3) + 1, 13), 3);
      expect(s.nearest((s.x(0) + s.x(1)) / 2, 13), 0);
      expect(s.nearest(9999, 13), 12);
    });

    test('the readout flips at 60% and stays inside the chart', () {
      const box = Size(100, 20);
      Offset at(double x, double y) =>
          ChartScale.readoutOffset(Offset(x, y), _size, box);
      expect(at(100, 100), const Offset(108, 90));
      expect(at(300, 100), const Offset(192, 90));
      expect(at(100, 18).dy, 24);
      expect(
        ChartScale.readoutOffset(
          const Offset(200, 100),
          _size,
          const Size(300, 20),
        ).dx,
        90,
      );
    });
  });

  group('chart strings', () {
    test('exist in en and fa; numbers in fa are isolated', () {
      const en = S(Locale('en'));
      const fa = S(Locale('fa'));
      expect(en.chartEmpty, 'Chart appears when inputs are valid');
      expect(en.chartReadout(3, '1,331.00'), 'Period 3:  1,331.00');
      expect(fa.chartPeriod(3), contains('\u20663\u2069'));
      expect(fa.chartReadout(3, '1,331.00'), contains('\u20661,331.00\u2069'));
      for (final (a, b) in [
        (en.chartEmpty, fa.chartEmpty),
        (en.chartCompTitle, fa.chartCompTitle),
        (en.chartStart, fa.chartStart),
        (en.chartPeriod(1), fa.chartPeriod(1)),
      ]) {
        expect(b, isNot(a));
      }
    });
  });

  group('ChartFrame', () {
    testWidgets('no data, or one value: frame and caption, no series',
        (tester) async {
      for (final data in [
        null,
        ChartData(
          values: const [1],
          startLabel: 'a',
          endLabel: 'b',
          readout: (i) => '$i',
        ),
      ]) {
        await tester.pumpWidget(
          _app(
            const Locale('en'),
            ChartFrame(title: 'Title', emptyText: 'Empty', data: data),
          ),
        );
        expect(find.text('Title'), findsOneWidget);
        expect(find.text('Empty'), findsOneWidget);
        expect(_plot, paints..line());
        expect(_plot, isNot(paints..path()));

        await tester.tapAt(tester.getCenter(_plot));
        await tester.pump();
        expect(_readout, findsNothing);
      }
    });
  });

  for (final locale in _locales) {
    final tag = locale.languageCode;
    final s = S(locale);

    group('compounding chart ($tag)', () {
      testWidgets('empty until the inputs give a result, and again after',
          (tester) async {
        await _pumpScreen(tester, locale);
        expect(find.text(s.chartCompTitle), findsOneWidget);
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(_plot, isNot(paints..path()));

        await _fill(tester);
        expect(find.text(s.chartEmpty), findsNothing);
        expect(_plot, paints..path(style: PaintingStyle.stroke));

        // A validation message leaves no stale curve behind.
        await _type(tester, 'n', '0');
        expect(find.text(s.chartEmpty), findsOneWidget);
        expect(_plot, isNot(paints..path()));
      });

      testWidgets('hover reads left to right and leaves with the mouse',
          (tester) async {
        await _pumpScreen(tester, locale);
        await _fill(tester);
        final rect = tester.getRect(_plot);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);

        await mouse.moveTo(rect.centerLeft + const Offset(2, 0));
        await tester.pump();
        expect(_readoutText(tester), s.chartReadout(0, '1,000.00'));

        await mouse.moveTo(rect.centerRight - const Offset(2, 0));
        await tester.pump();
        expect(_readoutText(tester), s.chartReadout(12, '3,138.43'));
        final box = tester.getRect(_readout);
        expect(box.left, greaterThanOrEqualTo(rect.left));
        expect(box.right, lessThanOrEqualTo(rect.right));

        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(_readout, findsNothing);
      });

      testWidgets('touch: tap shows it; a tap outside or new inputs remove it',
          (tester) async {
        await _pumpScreen(tester, locale);
        await _fill(tester);
        final left = tester.getRect(_plot).centerLeft + const Offset(2, 0);

        await tester.tapAt(left);
        await tester.pump();
        expect(_readout, findsOneWidget);
        await tester.tap(find.text(s.calcSubtitle('comp')));
        await tester.pump();
        expect(_readout, findsNothing);

        await tester.tapAt(left);
        await tester.pump();
        expect(_readout, findsOneWidget);
        await _type(tester, 'n', '6');
        expect(_readout, findsNothing);
      });

      testWidgets('third column when wide, else under the results',
          (tester) async {
        Rect row() => tester.getRect(find.byKey(CalculatorScreen.rowKey(6)));

        await _pumpScreen(tester, locale);
        final side = tester.getRect(_plot);
        expect(side.top, lessThan(row().top));
        // The column order mirrors in RTL; the axes inside do not.
        if (tag == 'fa') {
          expect(side.right, lessThan(row().left));
        } else {
          expect(side.left, greaterThan(row().right));
        }

        await _pumpScreen(tester, locale, width: 840);
        expect(tester.getRect(_plot).top, greaterThan(row().bottom));

        await _pumpScreen(tester, locale, width: 360);
        expect(tester.getRect(_plot).top, greaterThan(row().bottom));
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a calculator without a chart has no frame', (tester) async {
    await _pumpScreen(tester, const Locale('en'), id: 'kelly');
    expect(find.byType(ChartFrame), findsNothing);
  });
}
