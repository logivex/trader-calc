import 'package:flutter/material.dart';

import '../features/shortcuts/app_commands.dart';
import '../features/shortcuts/shortcut_tooltip.dart';
import '../l10n/strings.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/widgets.dart';
import 'brand.dart';
import 'nav_section.dart';
import 'shell_layout.dart';

/// Rail of docs/DESIGN.md section 6: 176 px wide, brand lockup on top, five
/// text items, Settings pinned to the bottom. No icons. One inline-end
/// hairline separates it from the next pane.
class NavRail extends StatelessWidget {
  const NavRail({
    super.key,
    required this.s,
    required this.selected,
    required this.onSelect,
  });

  final S s;
  final NavSection selected;
  final ValueChanged<NavSection> onSelect;

  Widget _item(BuildContext context, NavSection section) {
    final c = context.colors;
    final label = section.label(s);
    return NavTarget(
      semanticLabel: label,
      selected: selected == section,
      onTap: () => onSelect(section),
      minHeight: ShellLayout.railItemHeight,
      builder: (context, isSelected) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
            Gap.md, Gap.xs, Gap.md, Gap.xs),
        child: Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.type.body
              .copyWith(color: isSelected ? c.accent : c.textDim),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const main = [
      NavSection.calculators,
      NavSection.scientific,
      NavSection.simulator,
      NavSection.journal,
    ];
    return Container(
      width: ShellLayout.railWidth,
      decoration: BoxDecoration(
        color: c.surface,
        border: BorderDirectional(end: BorderSide(color: c.outline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The lockup is about 145 px wide: 176 - 1 hairline leaves 175, so
          // the end padding is small (16 + 8) to keep it from overflowing.
          const Padding(
            padding:
                EdgeInsetsDirectional.fromSTEB(Gap.md, Gap.lg, Gap.sm, Gap.lg),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: BrandLockup(),
            ),
          ),
          for (final section in main) _item(context, section),
          const Spacer(),
          ShortcutTooltip(
            command: (CommandKind.settings, 0),
            child: _item(context, NavSection.settings),
          ),
          const SizedBox(height: Gap.md),
        ],
      ),
    );
  }
}
