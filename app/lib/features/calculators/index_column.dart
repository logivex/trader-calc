import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import '../shortcuts/app_commands.dart';
import '../shortcuts/shortcut_tooltip.dart';
import 'calculators_home.dart';

/// The numbered calculator index of docs/DESIGN.md section 6: index caption
/// (01, 02 ...) plus title, grouped by question under a caption group label,
/// hairlines between rows. The selected row has accent text and a 2 px accent
/// rule at inline-start. No status dots, no icons.
///
/// It has no background and no width of its own: the shell puts it in a pane
/// (wide layout) or on a page (stacked layouts).
class IndexColumn extends StatelessWidget {
  const IndexColumn({
    super.key,
    required this.s,
    required this.selectedId,
    required this.onSelect,
  });

  final S s;

  /// Core id of the open calculator, or `null` when none is open.
  final String? selectedId;
  final ValueChanged<String> onSelect;

  /// Index caption of [id] (`01` ... `13`), numbered in index order.
  static String numberOf(String id) =>
      (calculatorOrder.indexOf(id) + 1).toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final rowHeight = Metrics.rowHeight(context);
    final children = <Widget>[];
    for (var g = 0; g < calculatorGroups.length; g++) {
      final group = calculatorGroups[g];
      children.add(_GroupLabel(s.groupTitle(group.key), first: g == 0));
      for (final id in group.ids) {
        final row = IndexRow(
          key: ValueKey('index-row-$id'),
          number: numberOf(id),
          title: s.calcTitle(id),
          selected: id == selectedId,
          minHeight: rowHeight,
          onTap: () => onSelect(id),
        );
        // Mod+1 to Mod+0 open the first ten.
        final position = calculatorOrder.indexOf(id);
        children.add(
          position < 10
              ? ShortcutTooltip(
                  command: (CommandKind.calculator, position),
                  child: row,
                )
              : row,
        );
      }
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: Gap.md),
      children: children,
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text, {required this.first});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        Gap.md,
        first ? Gap.md : Gap.lg,
        Gap.md,
        Gap.xs,
      ),
      child: Text(text, style: context.type.caption),
    );
  }
}

/// One row of the [IndexColumn].
class IndexRow extends StatelessWidget {
  const IndexRow({
    super.key,
    required this.number,
    required this.title,
    required this.selected,
    required this.minHeight,
    required this.onTap,
  });

  /// Width of the index caption slot (two tabular digits at 12 to 13 px).
  static const double numberSlot = 28;

  final String number;
  final String title;
  final bool selected;
  final double minHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    return NavTarget(
      semanticLabel: title,
      selected: selected,
      onTap: onTap,
      minHeight: minHeight,
      hairlineBelow: true,
      builder: (context, isSelected) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
            Gap.md, Gap.xs, Gap.md, Gap.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            SizedBox(
              width: numberSlot,
              child: Text(
                number,
                style: numberStyle
                    .merge(type.caption)
                    .copyWith(color: isSelected ? c.accent : c.textDim),
              ),
            ),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                    type.body.copyWith(color: isSelected ? c.accent : c.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
