import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/calculators/calc_providers.dart';
import 'package:trader_calc_app/features/journal/journal_form.dart';
import 'package:trader_calc_app/features/journal/journal_providers.dart';
import 'package:trader_calc_app/features/journal/journal_repository.dart';
import 'package:trader_calc_app/features/journal/journal_screen.dart';
import 'package:trader_calc_app/features/journal/journal_table.dart';
import 'package:trader_calc_app/features/journal/journal_trade.dart';
import 'package:trader_calc_app/features/settings/app_settings.dart';
import 'package:trader_calc_app/features/settings/key_value_store.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/widgets/widgets.dart';

const _locales = [Locale('en'), Locale('fa')];

class _BrokenRepository extends InMemoryJournalRepository {
  @override
  Future<JournalTrade> insert(TradeDraft draft, String ts) async =>
      throw StateError('disk full');
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Locale locale, {
  double width = 1280,
  JournalRepository? repository,
  Map<String, String>? saved,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final theme = buildTheme(Brightness.dark, locale)
      .copyWith(platform: TargetPlatform.linux);
  final repo = repository ??
      InMemoryJournalRepository(clock: () => DateTime(2026, 12, 13, 9, 5));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localeProvider.overrideWith((ref) => locale),
        keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore(saved)),
        journalRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: _locales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: theme,
        home: const Scaffold(body: JournalScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(JournalScreen)));
}

Finder _input(String field) => find.descendant(
      of: find.byKey(JournalScreen.fieldKey(field)),
      matching: find.byType(TextField),
    );

String _text(WidgetTester tester, String field) =>
    tester.widget<TextField>(_input(field)).controller!.text;

String _note(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(JournalScreen.noteKey)).data!;

Future<void> _enter(WidgetTester tester, Map<String, String> values) async {
  for (final entry in values.entries) {
    await tester.enterText(_input(entry.key), entry.value);
  }
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

const _good = {'qty': '2', 'entry': '100', 'exit': '110', 'fee': '0'};

void main() {
  for (final locale in _locales) {
    final s = S(locale);
    group(locale.languageCode, () {
      testWidgets('an empty journal shows one line; Clear all does nothing',
          (tester) async {
        await _pump(tester, locale);
        expect(find.byKey(JournalTable.emptyKey), findsOneWidget);
        await _tap(tester, JournalScreen.clearKey);
        expect(find.byKey(JournalScreen.clearConfirmKey), findsNothing);
        await _tap(tester, JournalScreen.undoKey);
        expect(tester.takeException(), isNull);
      });

      testWidgets('messages come in the Python order', (tester) async {
        await _pump(tester, locale);

        await _enter(tester, {'entry': 'abc'});
        await _tap(tester, JournalScreen.addKey);
        expect(_note(tester), s.journalError(TradeInputError.invalidNumber));

        await _enter(tester, {'entry': '-1'});
        await _tap(tester, JournalScreen.addKey);
        expect(_note(tester), s.journalError(TradeInputError.missingFields));

        await _enter(tester, {'qty': '1', 'exit': '5'});
        await _tap(tester, JournalScreen.addKey);
        expect(_note(tester), s.journalError(TradeInputError.notPositive));
        expect(find.byKey(JournalTable.emptyKey), findsOneWidget);
      });

      testWidgets('add logs the trade and keeps symbol and fee',
          (tester) async {
        await _pump(tester, locale);
        await _enter(tester, {'sym': 'btc', ..._good, 'risk': '10'});
        await _tap(tester, JournalScreen.addKey);

        expect(_note(tester), s.journalLogged('+20.00', '+2.00'));
        expect(find.text('BTC'), findsOneWidget);
        expect(find.text('12-13'), findsOneWidget);
        expect(_text(tester, 'sym'), 'btc');
        expect(_text(tester, 'fee'), '0');
        for (final field in ['qty', 'entry', 'exit', 'risk', 'note']) {
          expect(_text(tester, field), '', reason: field);
        }
      });

      testWidgets('delete then undo', (tester) async {
        await _pump(tester, locale);
        await _enter(tester, _good);
        await _tap(tester, JournalScreen.addKey);

        await _tap(tester, JournalTable.deleteKey(1));
        expect(_note(tester), s.journalDeleted);
        expect(find.byKey(JournalTable.emptyKey), findsOneWidget);

        await _tap(tester, JournalScreen.undoKey);
        expect(find.byKey(JournalTable.deleteKey(1)), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('clear all asks in place; undo brings the oldest first',
          (tester) async {
        await _pump(tester, locale);
        for (var i = 0; i < 2; i++) {
          await _enter(tester, _good);
          await _tap(tester, JournalScreen.addKey);
        }

        await _tap(tester, JournalScreen.clearKey);
        expect(find.text(s.journalClearQuestion(2)), findsOneWidget);
        await _tap(tester, JournalScreen.clearCancelKey);
        expect(find.byKey(JournalTable.deleteKey(2)), findsOneWidget);

        await _tap(tester, JournalScreen.clearKey);
        await _tap(tester, JournalScreen.clearConfirmKey);
        expect(find.byKey(JournalTable.emptyKey), findsOneWidget);

        await _tap(tester, JournalScreen.undoKey);
        expect(find.byKey(JournalTable.deleteKey(1)), findsOneWidget);
        expect(find.byKey(JournalTable.deleteKey(2)), findsNothing);
      });

      testWidgets('a storage failure is shown and the form is kept',
          (tester) async {
        await _pump(tester, locale, repository: _BrokenRepository());
        await _enter(tester, _good);
        await _tap(tester, JournalScreen.addKey);

        expect(_note(tester), s.journalStorageFailed);
        expect(_text(tester, 'entry'), '100');
      });

      for (final width in [360.0, 840.0, 1280.0]) {
        testWidgets('no overflow at $width', (tester) async {
          await _pump(tester, locale, width: width);
          await _enter(tester, {
            'sym': 'ABCDEFGHIJKL',
            'qty': '1000000',
            'entry': '123456.789',
            'exit': '223456.5',
            'risk': '1',
          });
          await _tap(tester, JournalScreen.addKey);
          await _tap(tester, JournalScreen.clearKey);
          expect(find.byType(TraderTextButton), findsWidgets);
          expect(tester.takeException(), isNull);
        });
      }
    });
  }

  testWidgets('the fee follows Settings, and Reset all empties the form',
      (tester) async {
    final container = await _pump(
      tester,
      const Locale('en'),
      saved: {
        'default_fee': '0.1',
        journalInputsKey: jsonEncode({'sym': 'ETH', 'side': 'Sideways'}),
      },
    );
    expect(_text(tester, 'fee'), '0.1');
    expect(_text(tester, 'sym'), 'ETH');
    expect(container.read(journalFormProvider)['side'], 'Long');

    container.read(calcInputsRetargetProvider);
    container
        .read(settingsProvider.notifier)
        .setDefault(CalcDefault.fee, '0.2');
    await tester.pumpAndSettle();
    expect(_text(tester, 'fee'), '0.2');

    container.read(resetAllInputsProvider)();
    await tester.pumpAndSettle();
    expect(_text(tester, 'sym'), '');
    expect(_text(tester, 'fee'), '0.2');
  });
}
