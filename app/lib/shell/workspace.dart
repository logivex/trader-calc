import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/widgets.dart';
import 'nav_section.dart';
import 'shell_layout.dart';

/// The workspace area: left-aligned at inline-start, never wider than 1120,
/// outer padding 24; spare width stays empty background.
class WorkspaceFrame extends StatelessWidget {
  const WorkspaceFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: ShellLayout.workspaceMaxWidth),
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: SingleChildScrollView(child: child),
        ),
      ),
    );
  }
}

/// Placeholder for a section that has no screen yet: its title only.
class SectionPlaceholder extends StatelessWidget {
  const SectionPlaceholder({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return WorkspaceFrame(
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(title, style: context.type.title),
      ),
    );
  }
}

/// Placeholder for an open calculator until its screen exists: the title,
/// and under 1100 px the text link back to the index.
class CalculatorPlaceholder extends StatelessWidget {
  const CalculatorPlaceholder({
    super.key,
    required this.s,
    required this.id,
    this.onBack,
  });

  static const backKey = ValueKey<String>('back-to-index');

  final S s;
  final String id;

  /// Shown as the text link ‹ Calculators when not null (stacked layouts).
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    // The chevron mirrors with the text direction (docs/DESIGN.md section 10).
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final back = onBack;
    return WorkspaceFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (back != null) ...[
            NavTarget(
              key: backKey,
              semanticLabel: NavSection.calculators.label(s),
              selected: false,
              onTap: back,
              rule: NavRule.none,
              shrinkWrap: true,
              minHeight: Metrics.rowHeight(context),
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(rtl ? '\u203A' : '\u2039', style: type.caption),
                  const SizedBox(width: Gap.xs),
                  Text(
                    NavSection.calculators.label(s),
                    style: type.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.md),
          ],
          Text(s.calcTitle(id), style: type.title),
        ],
      ),
    );
  }
}
