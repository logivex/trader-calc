import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calculators_home.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/shell/brand.dart';
import 'package:trader_calc_app/shell/nav_rail.dart';

const _phone = Size(390, 844);
const _wide = Size(1000, 800);
const _wideExtended = Size(1280, 800);

Future<void> _pump(
  WidgetTester tester, {
  Locale? locale,
  Size size = _phone,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (locale != null) localeProvider.overrideWith((ref) => locale),
      ],
      child: const TraderCalcApp(),
    ),
  );
  await tester.pumpAndSettle();
}

TextDirection _direction(WidgetTester tester) =>
    Directionality.of(tester.element(find.byType(Scaffold)));

void main() {
  group('default language (English)', () {
    testWidgets('is English, LTR, with the English calculator index',
        (tester) async {
      await _pump(tester);

      expect(_direction(tester), TextDirection.ltr);
      expect(find.text('Quick P/L'), findsOneWidget);
      expect(find.text('Position'), findsOneWidget);
      expect(find.text('Calculators'), findsOneWidget);
      // Nothing Persian on the default screen.
      expect(find.text('سود و زیان سریع'), findsNothing);
    });

    testWidgets('the window title is the English app name', (tester) async {
      await _pump(tester);

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.title, fullAppName);
      expect(app.locale, const Locale('en'));
      expect(app.supportedLocales, const [Locale('en'), Locale('fa')]);
    });

    testWidgets('index number sits before the title (start side)',
        (tester) async {
      await _pump(tester);

      final index = tester.getCenter(find.text('01')).dx;
      final title = tester.getCenter(find.text('Quick P/L')).dx;
      expect(index, lessThan(title));
    });
  });

  group('Persian (provider override)', () {
    testWidgets('is RTL with the Persian calculator index', (tester) async {
      await _pump(tester, locale: const Locale('fa'));

      expect(_direction(tester), TextDirection.rtl);
      expect(find.text('سود و زیان سریع'), findsOneWidget);
      expect(find.text('پوزیشن'), findsOneWidget);
      expect(find.text('ماشین‌حساب‌ها'), findsOneWidget);
      expect(find.text('Quick P/L'), findsNothing);
    });

    testWidgets('mirrors: index number sits after the title (start = right)',
        (tester) async {
      await _pump(tester, locale: const Locale('fa'));

      final index = tester.getCenter(find.text('01')).dx;
      final title = tester.getCenter(find.text('سود و زیان سریع')).dx;
      expect(index, greaterThan(title));
    });
  });

  group('brand and rail', () {
    testWidgets('the rail is on the right in Persian, content left of it',
        (tester) async {
      await _pump(tester, size: _wide, locale: const Locale('fa'));

      expect(_direction(tester), TextDirection.rtl);
      expect(find.byType(NavRail), findsOneWidget);
      expect(find.text('تنظیمات'), findsOneWidget);
      final rail = tester.getCenter(find.byType(NavRail)).dx;
      final content = tester.getCenter(find.byType(CalculatorsHome)).dx;
      expect(rail, greaterThan(content));
    });

    testWidgets('the brand lockup stays left to right in Persian',
        (tester) async {
      await _pump(tester, size: _wideExtended, locale: const Locale('fa'));

      // Only the rail lockup shows the brand: no eyebrow line above the title.
      expect(find.textContaining('LOGIVEX'), findsOneWidget);
      final wordmark = find.text('LOGIVEX');
      expect(
        Directionality.of(tester.element(wordmark)),
        TextDirection.ltr,
      );
      // Mark first, wordmark after it (left to right), even in RTL.
      final mark = tester.getCenter(find.byType(BrandMark)).dx;
      expect(mark, lessThan(tester.getCenter(wordmark).dx));
    });
  });
}
