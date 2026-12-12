import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trader_calc_app/app.dart';
import 'package:trader_calc_app/features/journal/journal_csv.dart';
import 'package:trader_calc_app/features/journal/journal_files.dart';
import 'package:trader_calc_app/features/journal/journal_providers.dart';
import 'package:trader_calc_app/features/journal/journal_repository.dart';
import 'package:trader_calc_app/features/journal/journal_screen.dart';
import 'package:trader_calc_app/l10n/strings.dart';
import 'package:trader_calc_app/theme/app_theme.dart';
import 'package:trader_calc_app/widgets/widgets.dart';

const _header = 'ts,sym,side,entry,exit,qty,fee,risk,pnl,r,note';
const _file = '$_header\r\n'
    '2026-01-02 03:04,BTC,Long,1.0,2.0,3.0,0.0,,3.0,,\r\n'
    '2026-01-02 03:05,ETH,Short,1.0,2.0,3.0,0.0,,-3.0,,\r\n';

class _FakeFiles implements JournalFiles {
  String? content;
  Uint8List? saved;
  Object? saveError;

  @override
  Future<bool> save({
    required String fileName,
    required Uint8List bytes,
    required String dialogTitle,
  }) async {
    if (saveError case final error?) throw error;
    saved = bytes;
    return true;
  }

  @override
  Future<Uint8List?> open({required String dialogTitle}) async {
    final text = content;
    return text == null ? null : utf8.encode(text);
  }
}

Future<void> _pump(
  WidgetTester tester,
  Locale locale,
  JournalRepository repository,
  JournalFiles files, {
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final theme = buildTheme(Brightness.dark, locale)
      .copyWith(platform: TargetPlatform.linux);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localeProvider.overrideWith((ref) => locale),
        journalRepositoryProvider.overrideWithValue(repository),
        journalFilesProvider.overrideWithValue(files),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('fa')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: theme,
        darkTheme: theme,
        home: const Scaffold(body: JournalScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(TraderTextButton, label));
  await tester.pumpAndSettle();
}

void main() {
  for (final locale in const [Locale('en'), Locale('fa')]) {
    final s = S(locale);
    final tag = locale.languageCode;

    group('journal CSV ($tag)', () {
      testWidgets('import adds trades, export writes them back',
          (tester) async {
        final repository = InMemoryJournalRepository();
        final files = _FakeFiles()..content = _file;
        await _pump(tester, locale, repository, files);

        await _press(tester, s.journalImport);
        expect(find.text(s.journalImported(2)), findsOneWidget);
        expect(await repository.load(), hasLength(2));
        // The figures are read again.
        expect(find.text(s.journalTradesSplit(1, 1)), findsOneWidget);

        await _press(tester, s.journalExport);
        expect(find.text(s.journalExported(2)), findsOneWidget);
        expect(utf8.decode(files.saved!), _file);
      });

      testWidgets('rejected rows are listed with their line', (tester) async {
        final repository = InMemoryJournalRepository();
        final files = _FakeFiles()..content = '${_file}x,y\r\n';
        await _pump(tester, locale, repository, files, width: 360);

        await _press(tester, s.journalImport);
        expect(find.text(s.journalImported(2)), findsOneWidget);
        expect(find.text(s.journalRejected(1)), findsOneWidget);
        expect(
          find.text(s.journalRow(4, s.csvColumnCount(11))),
          findsOneWidget,
        );
        expect(await repository.load(), hasLength(2));
      });

      testWidgets('a wrong file and a cancelled dialog add nothing',
          (tester) async {
        final repository = InMemoryJournalRepository();
        final files = _FakeFiles()..content = 'nope';
        await _pump(tester, locale, repository, files);

        await _press(tester, s.journalImport);
        expect(
          find.text(s.csvBadHeader(journalCsvColumns.join(','))),
          findsOneWidget,
        );

        files.content = null;
        await _press(tester, s.journalImport);
        expect(find.byKey(const ValueKey('journal-file-status')), findsNothing);
        expect(await repository.load(), isEmpty);
      });

      testWidgets('export explains an empty journal and a failed write',
          (tester) async {
        final repository = InMemoryJournalRepository();
        final files = _FakeFiles();
        await _pump(tester, locale, repository, files);

        await _press(tester, s.journalExport);
        expect(find.text(s.journalNothingToExport), findsOneWidget);
        expect(files.saved, isNull);

        files.content = _file;
        files.saveError = const FileSystemException(
          'write failed',
          'x.csv',
          OSError('Permission denied', 13),
        );
        await _press(tester, s.journalImport);
        await _press(tester, s.journalExport);
        expect(
          find.text(s.journalWriteFailed('Permission denied')),
          findsOneWidget,
        );
      });
    });
  }
}
