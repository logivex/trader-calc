import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/widgets.dart';
import 'nav_section.dart';
import 'shell_layout.dart';

/// Bottom navigation of docs/DESIGN.md section 6 (below 840 px): text only,
/// 12 px, 48 px high, short labels, a 2 px accent rule on top of the selected
/// item. The order mirrors in RTL.
class BottomNav extends StatelessWidget {
  const BottomNav({
    super.key,
    required this.s,
    required this.selected,
    required this.onSelect,
  });

  final S s;
  final NavSection selected;
  final ValueChanged<NavSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // DecoratedBox, not Container: the hairline must not add to the 48 px.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.outline)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final section in NavSection.values)
              Expanded(
                child: NavTarget(
                  semanticLabel: section.label(s),
                  selected: selected == section,
                  onTap: () => onSelect(section),
                  rule: NavRule.top,
                  minHeight: ShellLayout.bottomNavHeight,
                  alignment: Alignment.center,
                  builder: (context, isSelected) => Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                        Gap.xs, 0, Gap.xs, 0),
                    child: Text(
                      section.shortLabel(s),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: context.type.caption
                          .copyWith(color: isSelected ? c.accent : c.textDim),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
