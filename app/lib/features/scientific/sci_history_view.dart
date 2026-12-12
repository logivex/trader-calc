import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import 'sci_history.dart';

/// The history of the scientific calculator (Python `render_history`): a
/// header with the Clear action, one hint line, and the newest records first.
/// Tap an expression to load it, a result to insert it.
///
/// The pane follows the language (header and hint), but the records are math:
/// they stay left to right and end-aligned at the right edge, like the
/// display.
class SciHistoryView extends StatelessWidget {
  const SciHistoryView({
    super.key,
    required this.s,
    required this.records,
    required this.onExpression,
    required this.onResult,
    required this.onClear,
  });

  static const clearKey = ValueKey<String>('sci-history-clear');
  static const emptyKey = ValueKey<String>('sci-history-empty');
  static const listKey = ValueKey<String>('sci-history-list');
  static Key expressionKey(int i) => ValueKey<String>('sci-history-expr-$i');
  static Key resultKey(int i) => ValueKey<String>('sci-history-res-$i');

  final S s;

  /// The records to list, newest first.
  final List<SciRecord> records;
  final ValueChanged<SciRecord> onExpression;
  final ValueChanged<SciRecord> onResult;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Text(s.sciHistory, style: type.title)),
            const SizedBox(width: Gap.sm),
            TraderTextButton(
              key: clearKey,
              label: s.clearInputs,
              onPressed: onClear,
            ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        Text(s.sciHistoryHint, style: type.caption),
        const SizedBox(height: Gap.sm),
        Container(height: Metrics.hairline, color: c.outline),
        if (records.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Gap.md),
            child: Text(
              s.sciHistoryEmpty,
              key: emptyKey,
              style: type.caption,
            ),
          )
        else
          ConstrainedBox(
            constraints:
                const BoxConstraints(maxHeight: Metrics.sciHistoryMaxHeight),
            child: SingleChildScrollView(
              key: listKey,
              primary: false,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < records.length; i++)
                      _Record(
                        index: i,
                        record: records[i],
                        onExpression: () => onExpression(records[i]),
                        onResult: () => onResult(records[i]),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Record extends StatelessWidget {
  const _Record({
    required this.index,
    required this.record,
    required this.onExpression,
    required this.onResult,
  });

  final int index;
  final SciRecord record;
  final VoidCallback onExpression;
  final VoidCallback onResult;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: c.outline, width: Metrics.hairline),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Target(
            key: SciHistoryView.expressionKey(index),
            label: record.expr,
            onTap: onExpression,
            style: type.body.merge(numberStyle).copyWith(color: c.textDim),
          ),
          _Target(
            key: SciHistoryView.resultKey(index),
            label: '= ${plainDisplay(record.res)}',
            onTap: onResult,
            style: type.body.merge(numberStyle).copyWith(color: c.accent),
          ),
        ],
      ),
    );
  }
}

/// One tappable line of a record: row height at least, hover tint, no focus
/// stop (Up and Down recall from the keyboard).
class _Target extends StatefulWidget {
  const _Target({
    super.key,
    required this.label,
    required this.onTap,
    required this.style,
  });

  final String label;
  final VoidCallback onTap;
  final TextStyle style;

  @override
  State<_Target> createState() => _TargetState();
}

class _TargetState extends State<_Target> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: widget.label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Metrics.motion(context),
            curve: Curves.easeOut,
            color: _hover ? c.hoverTint : c.clear,
            constraints: BoxConstraints(minHeight: Metrics.rowHeight(context)),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
            child: Text(
              widget.label,
              textAlign: TextAlign.right,
              textDirection: TextDirection.ltr,
              style: widget.style,
            ),
          ),
        ),
      ),
    );
  }
}
