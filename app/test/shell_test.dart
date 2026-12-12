import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calc_evaluation.dart';
import 'package:trader_calc_app/features/calculators/calc_runner.dart';
import 'package:trader_calc_app/features/calculators/calculator_screen.dart';
import 'package:trader_calc_app/features/calculators/calculators_home.dart';
import 'package:trader_calc_app/features/calculators/index_column.dart';
import 'package:trader_calc_app/features/journal/journal_screen.dart';
import 'package:trader_calc_app/features/settings/settings_screen.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/shell/bottom_nav.dart';
import 'package:trader_calc_app/shell/nav_rail.dart';
import 'package:trader_calc_app/shell/nav_section.dart';
import 'package:trader_calc_app/shell/shell_layout.dart';
import 'package:trader_calc_app/shell/workspace.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/metrics.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_calc_app/widgets/widgets.dart';
import 'package:trader_core/trader_core.dart';

const _locales = [Locale('en'), Locale('fa')];
const _widths = [360.0, 840.0, 1280.0];
const _height = 900.0;

/// Pointer-device density (row height 28), like the desktop targets.
final _linux = TargetPlatformVariant.only(TargetPlatform.linux);

/// The Monte Carlo screen of the Simulator section runs off the UI thread in
/// the app; a widget test has no real isolate clock, so it answers at once.
Future<CalcOutcome> _runNow(
  String id,
  Map<String, Object?> values,
  Settings settings,
) async =>
    runCalcById(id, values, settings);

Future<void> _pump(
  WidgetTester tester,
  Locale locale,
  double width,
) async {
  tester.view.physicalSize = Size(width, _height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localeProvider.overrideWith((ref) => locale),
        calcRunnerProvider.overrideWithValue(_runNow),
      ],
      child: const TraderCalcApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _inRail(String text) =>
    find.descendant(of: find.byType(NavRail), matching: find.text(text));

Finder _row(String id) => find.byKey(ValueKey('index-row-$id'));

TraderColors _colors(WidgetTester tester) =>
    tester.element(find.byType(Scaffold)).colors;

/// The start (or top) rule of the nav target that contains [inside].
BorderSide _rule(WidgetTester tester, Finder target, {bool top = false}) {
  final box = tester.widget<AnimatedContainer>(
    find.descendant(of: target, matching: find.byKey(NavTarget.surfaceKey)),
  );
  final border = (box.decoration! as BoxDecoration).border!;
  return top ? (border as Border).top : (border as BorderDirectional).start;
}

Color? _textColor(WidgetTester tester, Finder target, String text) => tester
    .widget<Text>(find.descendant(of: target, matching: find.text(text)))
    .style!
    .color;

void main() {
  for (final locale in _locales) {
    final s = S(locale);
    final tag = locale.languageCode;

    group('layout ($tag)', () {
      testWidgets('360: bottom navigation and the index page', (tester) async {
        await _pump(tester, locale, 360);

        expect(tester.takeException(), isNull);
        expect(find.byType(BottomNav), findsOneWidget);
        expect(find.byType(NavRail), findsNothing);
        expect(find.byType(CalculatorsHome), findsOneWidget);
        expect(
          tester.getSize(find.byType(BottomNav)).height,
          ShellLayout.bottomNavHeight,
        );
        // Five equal items with the short labels, in a single row.
        for (final section in NavSection.values) {
          final label = find.text(section.shortLabel(s));
          expect(label, findsOneWidget, reason: section.name);
          final slot = tester.getRect(find.ancestor(
            of: label,
            matching: find.byType(NavTarget),
          ));
          expect(slot.width, closeTo(72, 0.01));
          expect(slot.height, ShellLayout.bottomNavHeight);
          expect(slot.contains(tester.getRect(label).center), isTrue,
              reason: section.name);
        }
        // Every calculator is listed, numbered 01..13.
        for (final id in calculatorOrder) {
          expect(find.text(s.calcTitle(id)), findsOneWidget, reason: id);
          expect(find.text(IndexColumn.numberOf(id)), findsOneWidget);
        }
      });

      testWidgets('840: rail and the index page, no index column',
          (tester) async {
        await _pump(tester, locale, 840);

        expect(tester.takeException(), isNull);
        expect(find.byType(NavRail), findsOneWidget);
        expect(find.byType(BottomNav), findsNothing);
        expect(find.byType(CalculatorsHome), findsOneWidget);
        expect(
          tester.getSize(find.byType(NavRail)).width,
          ShellLayout.railWidth,
        );
        for (final section in NavSection.values) {
          expect(_inRail(section.label(s)), findsOneWidget,
              reason: section.name);
        }
        // Settings is pinned below the other four.
        final settings = tester.getCenter(_inRail(s.navSettings)).dy;
        final journal = tester.getCenter(_inRail(s.navJournal)).dy;
        expect(settings, greaterThan(journal + 100));
      });

      testWidgets('1280: rail, index column and the first calculator',
          (tester) async {
        await _pump(tester, locale, 1280);

        expect(tester.takeException(), isNull);
        expect(find.byType(NavRail), findsOneWidget);
        expect(find.byType(CalculatorsHome), findsNothing);
        expect(find.byType(IndexColumn), findsOneWidget);
        expect(
          tester.getSize(find.byType(NavRail)).width,
          ShellLayout.railWidth,
        );
        expect(
          tester.getSize(find.byType(IndexColumn)).width,
          closeTo(ShellLayout.indexWidth, 1),
        );
        // The workspace shows the first calculator: its title appears in the
        // index and in the workspace.
        expect(find.byType(CalculatorScreen), findsOneWidget);
        expect(find.byType(CalculatorPlaceholder), findsNothing);
        expect(find.text(s.calcTitle('quick')), findsNWidgets(2));
        // No back link next to the index column.
        expect(find.byKey(CalculatorPlaceholder.backKey), findsNothing);

        final rail = tester.getRect(find.byType(NavRail));
        final index = tester.getRect(find.byType(IndexColumn));
        final work = tester.getRect(find.byType(CalculatorScreen));
        if (locale.languageCode == 'fa') {
          // Mirrored: rail at the right edge, then the index, then workspace.
          expect(rail.right, 1280);
          expect(index.right, lessThanOrEqualTo(rail.left + 0.01));
          expect(work.right, lessThanOrEqualTo(index.left + 0.01));
        } else {
          expect(rail.left, 0);
          expect(index.left, greaterThanOrEqualTo(rail.right - 0.01));
          expect(work.left, greaterThanOrEqualTo(index.right - 0.01));
        }
      }, variant: _linux);
    });

    group('navigation ($tag)', () {
      testWidgets('selected rail item: accent text and 2 px accent rule',
          (tester) async {
        await _pump(tester, locale, 1280);
        final c = _colors(tester);

        final calc = find.widgetWithText(NavTarget, s.navCalculators);
        final settings = find.widgetWithText(NavTarget, s.navSettings);
        final rule = _rule(tester, calc);
        expect(rule.color, c.accent);
        expect(rule.width, Metrics.rule);
        expect(_textColor(tester, calc, s.navCalculators), c.accent);
        // Unselected: transparent rule (it keeps its width), dim text.
        expect(_rule(tester, settings).color.a, 0);
        expect(_textColor(tester, settings, s.navSettings), c.textDim);
      });

      testWidgets('selected bottom item: accent text and a 2 px top rule',
          (tester) async {
        await _pump(tester, locale, 360);
        final c = _colors(tester);

        final calcLabel = NavSection.calculators.shortLabel(s);
        final calc = find.widgetWithText(NavTarget, calcLabel);
        final journal =
            find.widgetWithText(NavTarget, NavSection.journal.shortLabel(s));
        final rule = _rule(tester, calc, top: true);
        expect(rule.color, c.accent);
        expect(rule.width, Metrics.rule);
        expect(_rule(tester, journal, top: true).color.a, 0);
        expect(_textColor(tester, calc, calcLabel), c.accent);
      });

      testWidgets('1280: picking a calculator selects its index row',
          (tester) async {
        await _pump(tester, locale, 1280);
        final c = _colors(tester);

        expect(_rule(tester, _row('quick')).color, c.accent);
        expect(_rule(tester, _row('pnl')).color.a, 0);

        await tester.tap(_row('pnl'));
        await tester.pumpAndSettle();

        expect(_rule(tester, _row('pnl')).color, c.accent);
        expect(_rule(tester, _row('quick')).color.a, 0);
        expect(_textColor(tester, _row('pnl'), s.calcTitle('pnl')), c.accent);
        expect(_textColor(tester, _row('quick'), s.calcTitle('quick')), c.text);
        // The workspace follows (title in the index and in the workspace).
        expect(find.text(s.calcTitle('pnl')), findsNWidgets(2));
        expect(find.text(s.calcTitle('quick')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      for (final width in [360.0, 840.0]) {
        testWidgets('$width: open a calculator, back link returns to the index',
            (tester) async {
          await _pump(tester, locale, width);

          await tester.tap(_row('kelly'));
          await tester.pumpAndSettle();

          expect(find.byType(CalculatorsHome), findsNothing);
          expect(find.byType(CalculatorScreen), findsOneWidget);
          expect(find.byType(CalculatorPlaceholder), findsNothing);
          expect(find.text(s.calcTitle('kelly')), findsOneWidget);
          final back = find.byKey(CalculatorPlaceholder.backKey);
          expect(back, findsOneWidget);
          // The chevron mirrors with the direction: ‹ in LTR, › in RTL.
          final glyph = locale.languageCode == 'fa' ? '\u203A' : '\u2039';
          expect(
            find.descendant(of: back, matching: find.text(glyph)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: back, matching: find.text(s.navCalculators)),
            findsOneWidget,
          );

          await tester.tap(back);
          await tester.pumpAndSettle();

          expect(find.byType(CalculatorsHome), findsOneWidget);
          expect(find.byType(CalculatorPlaceholder), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('360: Calculators in the bottom bar returns to the index',
          (tester) async {
        await _pump(tester, locale, 360);

        await tester.tap(_row('dca'));
        await tester.pumpAndSettle();
        expect(find.byType(CalculatorsHome), findsNothing);

        await tester.tap(find.text(NavSection.calculators.shortLabel(s)));
        await tester.pumpAndSettle();
        expect(find.byType(CalculatorsHome), findsOneWidget);
      });

      testWidgets('Journal opens the journal screen, not a placeholder',
          (tester) async {
        await _pump(tester, locale, 1280);

        await tester.tap(_inRail(s.navJournal));
        await tester.pumpAndSettle();

        expect(find.byType(JournalScreen), findsOneWidget);
        expect(find.byType(SectionPlaceholder), findsNothing);
        expect(find.byType(IndexColumn), findsNothing);
        expect(find.text(s.journalTitle), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a section without a screen is a placeholder with its title',
          (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.dark, locale),
            home: Scaffold(body: SectionPlaceholder(title: s.navJournal)),
          ),
        );

        expect(find.byType(SectionPlaceholder), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SectionPlaceholder),
            matching: find.text(s.navJournal),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('Settings opens the settings screen', (tester) async {
        await _pump(tester, locale, 1280);

        await tester.tap(_inRail(s.navSettings));
        await tester.pumpAndSettle();

        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.byType(SectionPlaceholder), findsNothing);
        expect(find.byType(IndexColumn), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('360: every section opens without overflow', (tester) async {
        await _pump(tester, locale, 360);

        for (final section in NavSection.values) {
          await tester.tap(find.text(section.shortLabel(s)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: section.name);
        }
        // Settings was last.
        expect(find.byType(SettingsScreen), findsOneWidget);
      });
    });

    group('banned elements ($tag)', () {
      for (final width in _widths) {
        testWidgets('$width: no icons, status dots, eyebrow or ready count',
            (tester) async {
          await _pump(tester, locale, width);

          expect(find.byType(Icon), findsNothing);
          expect(find.byType(ImageIcon), findsNothing);
          expect(find.byType(NavigationBar), findsNothing);
          expect(find.byType(NavigationRail), findsNothing);
          expect(find.byType(ListTile), findsNothing);
          expect(find.byType(InkWell), findsNothing);
          // The status dots were round boxes.
          final dots = find.byWidgetPredicate((w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).shape == BoxShape.circle);
          expect(dots, findsNothing);
          expect(find.textContaining('\u00B7'), findsNothing);
          expect(find.textContaining('TRADER CALC'), findsNothing);
          expect(find.textContaining('ready'), findsNothing);
          expect(find.textContaining('آماده'), findsNothing);
        });
      }
    });
  }

  group('long Persian strings', () {
    const longTitle =
        'ماشین‌حساب بسیار طولانی برای بررسی شکستن خط در ستون فهرست و ریزش متن';

    for (final width in _widths) {
      testWidgets('$width: an index row wraps to two lines at most',
          (tester) async {
        tester.view.physicalSize = Size(width, _height);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        const locale = Locale('fa');
        // Stacked layouts use the window width (capped), the wide one 232.
        final paneWidth = width >= ShellLayout.indexBreakpoint
            ? ShellLayout.indexWidth
            : (width < ShellLayout.indexPageMaxWidth
                ? width
                : ShellLayout.indexPageMaxWidth);
        final theme = buildTheme(Brightness.dark, locale);
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: _locales,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: theme,
            darkTheme: theme,
            home: Scaffold(
              body: Align(
                alignment: AlignmentDirectional.topStart,
                child: SizedBox(
                  width: paneWidth,
                  child: const IndexRow(
                    number: '07',
                    title: longTitle,
                    selected: true,
                    minHeight: Metrics.rowPointer,
                    onTap: _noop,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final size = tester.getSize(find.byType(IndexRow));
        expect(size.width, paneWidth);
        expect(size.height, greaterThan(Metrics.rowPointer));
        // Two lines at most, then an ellipsis: bounded height.
        expect(size.height, lessThan(80));
      });
    }
  });
}

void _noop() {}
