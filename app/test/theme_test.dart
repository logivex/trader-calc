import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/theme/tokens.dart';
import 'package:trader_calc_app/theme/typography.dart';

const _en = Locale('en');
const _fa = Locale('fa');

/// WCAG contrast ratio of two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// family -> weight -> file name, read from the `fonts:` block of pubspec.yaml
/// (commented lines are ignored, so a commented-out block fails the tests).
Map<String, Map<int, String>> _declaredFonts() {
  final lines = File('pubspec.yaml')
      .readAsLinesSync()
      .where((l) => !l.trimLeft().startsWith('#'))
      .toList();
  final fonts = <String, Map<int, String>>{};
  String? family;
  String? asset;
  var weight = 400;
  void flush() {
    final f = family;
    final a = asset;
    if (f != null && a != null) {
      fonts.putIfAbsent(f, () => {})[weight] = a;
    }
    asset = null;
    weight = 400;
  }

  for (final raw in lines) {
    final l = raw.trim();
    if (l.startsWith('- family:')) {
      flush();
      family = l.substring('- family:'.length).trim();
    } else if (l.startsWith('- asset:') && family != null) {
      flush();
      asset = l.substring('- asset:'.length).trim();
    } else if (l.startsWith('weight:') && asset != null) {
      weight = int.parse(l.substring('weight:'.length).trim());
    }
  }
  flush();
  return fonts;
}

void main() {
  group('font files', () {
    const files = [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Vazirmatn-Regular.ttf',
      'Vazirmatn-Medium.ttf',
      'OFL-Inter.txt',
      'OFL-Vazirmatn.txt',
    ];

    test('exist and are not empty', () {
      for (final f in files) {
        final file = File('assets/fonts/$f');
        expect(file.existsSync(), isTrue, reason: f);
        expect(file.lengthSync(), greaterThan(1000), reason: f);
      }
    });

    test('are declared in pubspec.yaml with the right weights', () {
      final fonts = _declaredFonts();
      expect(fonts.keys.toSet(), {Fonts.inter, Fonts.vazirmatn});
      expect(fonts[Fonts.inter], {
        400: 'assets/fonts/Inter-Regular.ttf',
        500: 'assets/fonts/Inter-Medium.ttf',
        600: 'assets/fonts/Inter-SemiBold.ttf',
      });
      expect(fonts[Fonts.vazirmatn], {
        400: 'assets/fonts/Vazirmatn-Regular.ttf',
        500: 'assets/fonts/Vazirmatn-Medium.ttf',
      });
    });

    test('every .ttf in assets/fonts is declared (and nothing else is)', () {
      final declared = {
        for (final w in _declaredFonts().values) ...w.values,
      };
      final onDisk = Directory('assets/fonts')
          .listSync()
          .whereType<File>()
          .map((f) => f.path.replaceAll('\\', '/'))
          .where((p) => p.endsWith('.ttf'))
          .toSet();
      expect(declared, onDisk);
    });

    test('the OFL texts are declared as assets', () {
      final pubspec = File('pubspec.yaml')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('#'))
          .join('\n');
      expect(pubspec, contains('- assets/fonts/OFL-Inter.txt'));
      expect(pubspec, contains('- assets/fonts/OFL-Vazirmatn.txt'));
    });
  });

  group('colour tokens', () {
    test('values of docs/DESIGN.md section 3.1', () {
      const d = TraderColors.dark;
      expect(d.bg, const Color(0xFF0F1114));
      expect(d.textDim, const Color(0xFF8B9099));
      expect(d.pos, const Color(0xFF4FBF8F));
      expect(d.neg, const Color(0xFFE5667A));
      expect(d.warn, const Color(0xFFD9A441));
      const l = TraderColors.light;
      expect(l.bg, const Color(0xFFF4F2EC));
      expect(l.textDim, const Color(0xFF65686F));
      expect(l.pos, const Color(0xFF0B7752));
      expect(l.neg, const Color(0xFFC12F44));
      expect(l.warn, const Color(0xFF8E5E15));
    });

    test('no pure black or white', () {
      for (final c in [TraderColors.dark, TraderColors.light]) {
        for (final v in [
          c.bg,
          c.surface,
          c.surfaceHigh,
          c.outline,
          c.text,
          c.textDim,
          c.accent,
          c.onAccent,
          c.pos,
          c.neg,
          c.warn,
        ]) {
          expect(v, isNot(const Color(0xFF000000)));
          expect(v, isNot(const Color(0xFFFFFFFF)));
        }
      }
    });

    test('textDim, pos, neg, warn have contrast >= 4.5 on bg and surfaceHigh',
        () {
      final themes = {'dark': TraderColors.dark, 'light': TraderColors.light};
      themes.forEach((name, c) {
        final fg = {
          'textDim': c.textDim,
          'pos': c.pos,
          'neg': c.neg,
          'warn': c.warn,
        };
        for (final bg in {'bg': c.bg, 'surfaceHigh': c.surfaceHigh}.entries) {
          fg.forEach((token, color) {
            expect(
              _contrast(color, bg.value),
              greaterThanOrEqualTo(4.5),
              reason: '$name: $token on ${bg.key}',
            );
          });
        }
      });
    });

    test('Gap and Radii', () {
      expect(Gap.xxs, 2);
      expect(Gap.xs, 4);
      expect(Gap.sm, 8);
      expect(Gap.mid, 12);
      expect(Gap.md, 16);
      expect(Gap.lg, 24);
      expect(Gap.xl, 40);
      expect(Radii.sm, 2);
    });
  });

  group('typography', () {
    test('numberStyle names Inter with tabular figures and slashed zero', () {
      expect(numberStyle.fontFamily, Fonts.inter);
      const tabular = FontFeature.tabularFigures();
      const slashed = FontFeature.slashedZero();
      expect(numberStyle.fontFeatures, contains(tabular));
      expect(numberStyle.fontFeatures, contains(slashed));
    });

    test('English sizes, weights and line height', () {
      final t = TraderType.forLocale(_en, TraderColors.dark);
      expect(t.display.fontSize, 28);
      expect(t.displayCompact.fontSize, 24);
      expect(t.title.fontSize, 18);
      expect(t.body.fontSize, 13);
      expect(t.caption.fontSize, 12);
      expect(t.display.fontWeight, FontWeight.w500);
      expect(t.title.fontWeight, FontWeight.w500);
      expect(t.body.fontWeight, FontWeight.w400);
      expect(t.caption.fontWeight, FontWeight.w400);
      expect(t.body.height, 1.4);
      expect(t.caption.height, 1.4);
      expect(t.caption.color, TraderColors.dark.textDim);
      expect(t.body.color, TraderColors.dark.text);
    });

    test('Persian: body and caption 1 px larger, wrapping height 1.7', () {
      final t = TraderType.forLocale(_fa, TraderColors.light);
      expect(t.body.fontSize, 14);
      expect(t.caption.fontSize, 13);
      expect(t.body.height, 1.7);
      expect(t.caption.height, 1.7);
      // Title and figures do not change.
      expect(t.title.fontSize, 18);
      expect(t.display.fontSize, 28);
      expect(t.display.height, 1.4);
    });

    test('every style is Inter with a Vazirmatn fallback', () {
      for (final locale in [_en, _fa]) {
        final t = TraderType.forLocale(locale, TraderColors.dark);
        for (final s in [
          t.display,
          t.displayCompact,
          t.title,
          t.body,
          t.caption,
          t.wordmark,
        ]) {
          expect(s.fontFamily, Fonts.inter);
          expect(s.fontFamilyFallback, contains(Fonts.vazirmatn));
        }
      }
    });

    test('figures (display) keep tabular digits and slashed zero', () {
      final t = TraderType.forLocale(_fa, TraderColors.dark);
      for (final s in [t.display, t.displayCompact]) {
        expect(s.fontFeatures, contains(const FontFeature.tabularFigures()));
        expect(s.fontFeatures, contains(const FontFeature.slashedZero()));
      }
    });

    test('only weights 400 and 500, and no letter-spacing but the wordmark',
        () {
      for (final locale in [_en, _fa]) {
        final t = TraderType.forLocale(locale, TraderColors.dark);
        final styles = [
          t.display,
          t.displayCompact,
          t.title,
          t.body,
          t.caption,
        ];
        for (final s in styles) {
          expect(
            s.fontWeight == FontWeight.w400 || s.fontWeight == FontWeight.w500,
            isTrue,
          );
          expect(s.letterSpacing, 0);
          expect(s.fontSize, greaterThanOrEqualTo(12));
        }
      }
    });

    test('wordmark is Inter 13 / 600 with +2.6 spacing', () {
      final w = TraderType.forLocale(_en, TraderColors.dark).wordmark;
      expect(w.fontFamily, Fonts.inter);
      expect(w.fontSize, 13);
      expect(w.fontWeight, FontWeight.w600);
      expect(w.letterSpacing, 2.6);
    });
  });

  group('theme', () {
    test('builds for en and fa, dark and light', () {
      for (final locale in [_en, _fa]) {
        for (final b in Brightness.values) {
          final theme = buildTheme(b, locale);
          expect(theme.brightness, b);
          expect(theme.extension<TraderColors>(), isNotNull);
          expect(theme.extension<TraderType>(), isNotNull);
          expect(theme.textTheme.bodyMedium!.fontFamily, Fonts.inter);
          expect(theme.textTheme.bodyMedium!.letterSpacing, 0);
        }
      }
    });

    test('text theme follows the locale', () {
      final en = buildTheme(Brightness.dark, _en).textTheme;
      final fa = buildTheme(Brightness.dark, _fa).textTheme;
      expect(en.bodyMedium!.fontSize, 13);
      expect(fa.bodyMedium!.fontSize, 14);
      expect(en.bodySmall!.fontSize, 12);
      expect(fa.bodySmall!.fontSize, 13);
    });

    Future<double?> bodySize(WidgetTester tester, Locale? locale) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            if (locale != null) localeProvider.overrideWith((ref) => locale),
          ],
          child: const TraderCalcApp(),
        ),
      );
      await tester.pumpAndSettle();
      final ctx = tester.element(find.byType(Scaffold).first);
      return Theme.of(ctx).textTheme.bodyMedium!.fontSize;
    }

    testWidgets('the app theme is the English one by default', (tester) async {
      expect(await bodySize(tester, null), 13);
    });

    testWidgets('the app theme follows localeProvider (fa)', (tester) async {
      expect(await bodySize(tester, _fa), 14);
    });
  });
}
