import 'dart:convert';
import 'dart:io' show FileSystemException;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../l10n/strings.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import 'journal_csv.dart';
import 'journal_files.dart';
import 'journal_providers.dart';
import 'journal_trade.dart';

/// How many rejected rows are listed one by one.
const int journalShownProblems = 5;

/// The words for one rejected row, in the language of [s].
String journalProblemText(S s, CsvProblem problem) {
  final column = problem.column ?? '';
  final reason = switch (problem.error) {
    CsvRowError.quoting => s.csvQuoting,
    CsvRowError.unclosed => s.csvUnclosed,
    CsvRowError.columnCount => s.csvColumnCount(journalCsvColumns.length),
    CsvRowError.date => s.csvDate,
    CsvRowError.side => s.csvSide,
    CsvRowError.number => s.csvNumberError(column),
    CsvRowError.notPositive => s.csvNotPositive(column),
    CsvRowError.negative => s.csvNegative(column),
    CsvRowError.tooLong => s.csvTooLong(column),
  };
  return s.journalRow(problem.line, reason);
}

String _fileErrorText(S s, CsvFileError error) => switch (error) {
      CsvFileError.notUtf8 => s.csvNotUtf8,
      CsvFileError.header => s.csvBadHeader(journalCsvColumns.join(',')),
      CsvFileError.noRows => s.csvNoRows,
    };

/// The outcome of the last action. The words are made when it is drawn, so a
/// change of language translates it too.
typedef _Status = ({bool warn, List<String> Function(S s) lines});

/// The journal's Export CSV and Import CSV buttons with the line that says how
/// the last one went. Import only ever adds trades.
class JournalFileActions extends ConsumerStatefulWidget {
  const JournalFileActions({super.key});

  static const statusKey = ValueKey<String>('journal-file-status');

  @override
  ConsumerState<JournalFileActions> createState() => _JournalFileActionsState();
}

class _JournalFileActionsState extends ConsumerState<JournalFileActions> {
  _Status? _status;
  bool _busy = false;

  /// One dialog at a time: a press while one is open does nothing.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    setState(() => _status = null);
    try {
      await action();
    } finally {
      _busy = false;
    }
  }

  void _show(List<String> Function(S s) lines, {bool warn = true}) {
    if (mounted) setState(() => _status = (warn: warn, lines: lines));
  }

  Future<void> _export() async {
    final files = ref.read(journalFilesProvider);
    final repository = ref.read(journalRepositoryProvider);
    final title = ref.read(stringsProvider).journalExport;

    final List<JournalTrade> trades;
    try {
      trades = await repository.load();
    } catch (_) {
      return _show((s) => [s.journalLoadFailed]);
    }
    if (trades.isEmpty) return _show((s) => [s.journalNothingToExport]);

    try {
      final saved = await files.save(
        fileName: journalCsvFileName,
        bytes: utf8.encode(encodeJournalCsv(trades)),
        dialogTitle: title,
      );
      if (saved) {
        _show((s) => [s.journalExported(trades.length)], warn: false);
      }
    } catch (error) {
      final reason = error is FileSystemException
          ? error.osError?.message ?? error.message
          : null;
      _show((s) => [s.journalWriteFailed(reason)]);
    }
  }

  Future<void> _import() async {
    final files = ref.read(journalFilesProvider);
    final repository = ref.read(journalRepositoryProvider);
    final title = ref.read(stringsProvider).journalImport;

    final Uint8List? bytes;
    try {
      bytes = await files.open(dialogTitle: title);
    } catch (_) {
      return _show((s) => [s.journalFileReadFailed]);
    }
    if (bytes == null) return;

    final JournalCsvContent content;
    try {
      content = decodeJournalCsv(bytes);
    } on JournalCsvException catch (error) {
      return _show((s) => [_fileErrorText(s, error.error)]);
    }

    var added = 0;
    if (content.trades.isNotEmpty) {
      try {
        added = await repository.addAll(content.trades);
      } catch (_) {
        return _show((s) => [s.journalImportSaveFailed]);
      }
      if (mounted) ref.invalidate(journalTradesProvider);
    }

    final problems = content.problems;
    final hidden = problems.length - journalShownProblems;
    _show(
      (s) => [
        s.journalImported(added),
        if (problems.isNotEmpty) s.journalRejected(problems.length),
        for (final p in problems.take(journalShownProblems))
          journalProblemText(s, p),
        if (hidden > 0) s.journalRejectedMore(hidden),
      ],
      warn: problems.isNotEmpty,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final status = _status;
    final style = context.type.caption;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              TraderTextButton(
                label: s.journalImport,
                onPressed: () => _run(_import),
              ),
              TraderTextButton(
                label: s.journalExport,
                onPressed: () => _run(_export),
              ),
            ],
          ),
        ),
        if (status != null)
          Padding(
            key: JournalFileActions.statusKey,
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final line in status.lines(s))
                    Text(
                      line,
                      style: status.warn
                          ? style.copyWith(color: context.colors.warn)
                          : style,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
