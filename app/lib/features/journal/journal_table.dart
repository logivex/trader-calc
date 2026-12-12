import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:trader_core/trader_core.dart';

import '../../l10n/calc_texts.dart';
import '../../l10n/strings.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import 'journal_trade.dart';

/// Python shows the newest 300 trades.
const int journalVisibleRows = 300;

/// The list of trades, newest first (Python `render_list` and `_row`), as a
/// ruled table. Numbers are never cut: a table wider than its pane scrolls
/// sideways. Only P&L and R carry the tone colour.
class JournalTable extends StatelessWidget {
  const JournalTable({
    super.key,
    required this.s,
    required this.trades,
    required this.onDelete,
  });

  static const emptyKey = ValueKey<String>('journal-empty');
  static ValueKey<String> deleteKey(int id) =>
      ValueKey<String>('journal-delete-$id');

  final S s;

  /// Oldest first, as the repository gives them.
  final List<JournalTrade> trades;
  final ValueChanged<int> onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    if (trades.isEmpty) {
      return Text(s.journalEmpty, key: emptyKey, style: type.caption);
    }
    final rows = trades.reversed.take(journalVisibleRows).toList();
    final figure = type.body.merge(numberStyle);

    /// One numeric column: points line up although the core strips zeros.
    List<Widget> numbers(List<String> texts, {List<Color>? colors}) {
      final parts = [for (final t in texts) NumberParts.tryParse(t)];
      var fraction = 0.0;
      for (final p in parts) {
        if (p == null) continue;
        final painter = TextPainter(
          text: TextSpan(text: p.fraction, style: figure),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        fraction = math.max(fraction, painter.width);
        painter.dispose();
      }
      return [
        for (var i = 0; i < texts.length; i++)
          _Number(
            text: texts[i],
            parts: parts[i],
            fractionWidth: fraction,
            style: colors == null ? figure : figure.copyWith(color: colors[i]),
          ),
      ];
    }

    Color toneColor(double x) => x > 0 ? c.pos : (x < 0 ? c.neg : c.textDim);
    final colors = [for (final t in rows) toneColor(t.pnl)];
    final entries = numbers([for (final t in rows) fmtNum(t.entry)]);
    final exits = numbers([for (final t in rows) fmtNum(t.exit)]);
    final pnls = numbers(
      [for (final t in rows) fmtSMoney(t.pnl)],
      colors: colors,
    );
    final rs = numbers(
      [
        for (final t in rows)
          t.r == null
              ? ''
              : '${fmtFixed(t.r!, 2, grouping: false, showPlus: true)}R',
      ],
      colors: colors,
    );

    Widget cell(Widget child, {bool number = false}) => ConstrainedBox(
          constraints: BoxConstraints(minHeight: Metrics.rowHeight(context)),
          child: Align(
            // Numbers are right-aligned in both directions.
            alignment: number
                ? Alignment.centerRight
                : AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: Gap.mid),
              child: child,
            ),
          ),
        );
    Widget head(String text, {bool number = false}) =>
        cell(Text(text, style: type.caption), number: number);

    final line = BoxDecoration(
      border: Border(
        bottom: BorderSide(color: c.outline, width: Metrics.hairline),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            columnWidths: const {1: IntrinsicColumnWidth(flex: 1)},
            defaultVerticalAlignment: TableCellVerticalAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              TableRow(
                decoration: line,
                children: [
                  head(s.journalDate),
                  head(s.journalSymbol),
                  head(s.journalSide),
                  head(s.journalEntry, number: true),
                  head(s.journalExit, number: true),
                  head(s.journalPnl, number: true),
                  head(s.journalR, number: true),
                  head(''),
                ],
              ),
              for (var i = 0; i < rows.length; i++)
                TableRow(
                  decoration: line,
                  children: [
                    cell(Text(
                      _day(rows[i].ts),
                      textDirection: TextDirection.ltr,
                      style: figure,
                    )),
                    cell(Text(rows[i].symbol, style: type.body)),
                    cell(Text(
                      s.calcText('choice.${rows[i].side.name}'),
                      style: type.body,
                    )),
                    cell(entries[i], number: true),
                    cell(exits[i], number: true),
                    cell(pnls[i], number: true),
                    cell(rs[i], number: true),
                    NavTarget(
                      key: deleteKey(rows[i].id),
                      semanticLabel: s.journalDelete(rows[i].symbol),
                      selected: false,
                      rule: NavRule.none,
                      shrinkWrap: true,
                      minHeight: Metrics.rowHeight(context),
                      onTap: () => onDelete(rows[i].id),
                      builder: (context, _) => Padding(
                        padding:
                            const EdgeInsets.symmetric(horizontal: Gap.mid),
                        child: Text('\u00D7', style: type.caption),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Python `ts[5:10]`: month and day. A damaged time shows as it is.
String _day(String ts) => ts.length >= 10 ? ts.substring(5, 10) : ts;

class _Number extends StatelessWidget {
  const _Number({
    required this.text,
    required this.parts,
    required this.fractionWidth,
    required this.style,
  });

  final String text;
  final NumberParts? parts;
  final double fractionWidth;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final p = parts;
    Widget part(String t) =>
        Text(t, textDirection: TextDirection.ltr, style: style);
    if (p == null) return part(plainDisplay(text));
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        part(p.head),
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: fractionWidth),
          child: part(p.fraction),
        ),
        if (p.suffix.isNotEmpty) part(p.suffix),
      ],
    );
  }
}
