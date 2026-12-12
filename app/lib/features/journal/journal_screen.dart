import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../../app.dart';
import '../../l10n/calc_texts.dart';
import '../../l10n/strings.dart';
import '../../shell/workspace.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import 'journal_controller.dart';
import 'journal_form.dart';
import 'journal_table.dart';
import 'journal_trade.dart';

/// The trade journal (Python `JournalPage`): the form, the message line and
/// the table with delete, Undo and Clear all. Clear all asks in place.
class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key});

  static const addKey = ValueKey<String>('journal-add');
  static const resetKey = ValueKey<String>('journal-reset');
  static const undoKey = ValueKey<String>('journal-undo');
  static const clearKey = ValueKey<String>('journal-clear');
  static const clearConfirmKey = ValueKey<String>('journal-clear-confirm');
  static const clearCancelKey = ValueKey<String>('journal-clear-cancel');
  static const noteKey = ValueKey<String>('journal-note');
  static ValueKey<String> fieldKey(String field) =>
      ValueKey<String>('journal-field-$field');

  /// Content width from which the form and the table sit side by side.
  static const double twoColumnFrom = 912;
  static const double formWidth = 320;

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  final Map<String, TextEditingController> _texts = {};
  final FocusNode _entryFocus = FocusNode(debugLabel: 'journal-entry');
  bool _confirmingClear = false;

  @override
  void initState() {
    super.initState();
    ref.read(journalFormProvider).forEach((key, text) {
      if (key != JournalField.side) {
        _texts[key] = TextEditingController(text: text);
      }
    });
  }

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    _entryFocus.dispose();
    super.dispose();
  }

  JournalFormController get _form => ref.read(journalFormProvider.notifier);
  JournalController get _journal => ref.read(journalProvider.notifier);

  /// Reset form, a logged trade or a changed default: show the new texts.
  void _sync(Map<String, String> texts) {
    _texts.forEach((key, controller) {
      final text = texts[key] ?? '';
      if (controller.text != text) {
        controller.value = TextEditingValue(text: text);
      }
    });
  }

  Future<void> _add() async {
    final added = await _journal.add();
    if (added && mounted) _entryFocus.requestFocus();
  }

  Widget _number(S s, String field, String label, {FocusNode? focusNode}) =>
      NumberField(
        key: JournalScreen.fieldKey(field),
        label: label,
        controller: _texts[field],
        focusNode: focusNode,
        invalidText: s.msg(const Msg('page.invalid')),
        onChanged: (text) => _form.set(field, text),
      );

  Widget _formPane(S s, Map<String, String> texts, JournalNote? note) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedChoice<String>(
          key: JournalScreen.fieldKey(JournalField.side),
          options: [
            for (final side in TradeSide.values)
              SegmentOption(
                value: side.code,
                label: s.calcText('choice.${side.name}'),
              ),
          ],
          value: texts[JournalField.side]!,
          onChanged: (v) => _form.set(JournalField.side, v),
        ),
        TextRow(
          key: JournalScreen.fieldKey(JournalField.symbol),
          label: s.journalSymbol,
          controller: _texts[JournalField.symbol]!,
          textDirection: TextDirection.ltr,
          autofocus: !Metrics.isTouch(context),
          onChanged: (text) => _form.set(JournalField.symbol, text),
        ),
        _number(s, JournalField.quantity, s.journalQuantity),
        _number(s, JournalField.entry, s.journalEntryPrice,
            focusNode: _entryFocus),
        _number(s, JournalField.exit, s.journalExitPrice),
        _number(s, JournalField.fee, s.journalFee),
        _number(s, JournalField.risk, s.journalRisk),
        TextRow(
          key: JournalScreen.fieldKey(JournalField.note),
          label: s.journalNoteLabel,
          controller: _texts[JournalField.note]!,
          onChanged: (text) => _form.set(JournalField.note, text),
          onSubmitted: () => unawaited(_add()),
        ),
        const SizedBox(height: Gap.md),
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.xs,
          children: [
            TraderTextButton(
              key: JournalScreen.addKey,
              label: s.journalAdd,
              filled: true,
              onPressed: () => unawaited(_add()),
            ),
            TraderTextButton(
              key: JournalScreen.resetKey,
              label: s.journalResetForm,
              onPressed: _form.reset,
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        _noteLine(s, c, note),
      ],
    );
  }

  /// Keeps its height when empty, so nothing below jumps.
  Widget _noteLine(S s, TraderColors c, JournalNote? note) {
    final (String, Tone) line = switch (note) {
      null => ('', Tone.neu),
      TradeRefused(:final error) => (s.journalError(error), Tone.warn),
      TradeLogged(:final pnl, :final r) => (
          s.journalLogged(
            fmtSMoney(pnl),
            r == null ? null : fmtFixed(r, 2, grouping: false, showPlus: true),
          ),
          pnl >= 0 ? Tone.pos : Tone.neg,
        ),
      TradeDeleted() => (s.journalDeleted, Tone.warn),
      StorageFailed() => (s.journalStorageFailed, Tone.warn),
    };
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: Metrics.rowHeight(context)),
      child: Semantics(
        liveRegion: true,
        child: Text(
          line.$1,
          key: JournalScreen.noteKey,
          style: context.type.caption.copyWith(color: c.tone(line.$2)),
        ),
      ),
    );
  }

  /// Undo and Clear all, or the inline question of Clear all.
  Widget _actions(S s, int count) {
    if (_confirmingClear && count > 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.journalClearQuestion(count),
            style: context.type.body.copyWith(color: context.colors.warn),
          ),
          const SizedBox(height: Gap.xs),
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.xs,
            children: [
              TraderTextButton(
                key: JournalScreen.clearConfirmKey,
                label: s.journalClearConfirm,
                onPressed: () {
                  setState(() => _confirmingClear = false);
                  unawaited(_journal.clearAll());
                },
              ),
              TraderTextButton(
                key: JournalScreen.clearCancelKey,
                label: s.cancelLabel,
                autofocus: true,
                onPressed: () => setState(() => _confirmingClear = false),
              ),
            ],
          ),
        ],
      );
    }
    return Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.xs,
      children: [
        TraderTextButton(
          key: JournalScreen.undoKey,
          label: s.journalUndo,
          onPressed: () => unawaited(_journal.undoDelete()),
        ),
        TraderTextButton(
          key: JournalScreen.clearKey,
          label: s.journalClearAll,
          // Python: nothing happens on an empty journal.
          onPressed: () {
            if (count > 0) setState(() => _confirmingClear = true);
          },
        ),
      ],
    );
  }

  Widget _tablePane(S s, List<JournalTrade>? trades) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _actions(s, trades?.length ?? 0),
        ),
        const SizedBox(height: Gap.sm),
        if (trades != null)
          JournalTable(
            s: s,
            trades: trades,
            onDelete: (id) => unawaited(_journal.delete(id)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final texts = ref.watch(journalFormProvider);
    ref.listen<Map<String, String>>(
      journalFormProvider,
      (_, next) => _sync(next),
    );
    final journal = ref.watch(journalProvider);
    final type = context.type;
    return WorkspaceFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.journalTitle, style: type.title),
          const SizedBox(height: Gap.xs),
          Text(s.journalSubtitle, style: type.caption),
          const SizedBox(height: Gap.lg),
          LayoutBuilder(
            builder: (context, box) {
              // The texts live in this State, so they survive a change of
              // layout.
              if (box.maxWidth >= JournalScreen.twoColumnFrom) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: JournalScreen.formWidth,
                      child: _formPane(s, texts, journal.note),
                    ),
                    const SizedBox(width: Gap.xl),
                    Expanded(child: _tablePane(s, journal.trades)),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _formPane(s, texts, journal.note),
                  const SizedBox(height: Gap.lg),
                  _tablePane(s, journal.trades),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
