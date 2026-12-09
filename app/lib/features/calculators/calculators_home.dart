import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../shell/nav_section.dart';
import '../../shell/shell_layout.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import 'index_column.dart';

class CalcGroup {
  const CalcGroup(this.key, this.ids);

  final String key;
  final List<String> ids;
}

/// Calculators grouped by the question they answer, not as 13 identical tiles.
const calculatorGroups = <CalcGroup>[
  CalcGroup('position', ['quick', 'pnl', 'size', 'scale', 'dca']),
  CalcGroup('risk', ['rr', 'liq', 'dd', 'kelly']),
  CalcGroup('plan', ['fund', 'comp']),
  CalcGroup('levels', ['fib', 'pivot']),
];

/// All calculator ids in index order (the numbering of the index).
final calculatorOrder = <String>[
  for (final g in calculatorGroups) ...g.ids,
];

/// The index as a page: the first screen of the Calculators section below
/// 1100 px (docs/DESIGN.md section 7). From 1100 px the shell shows the
/// [IndexColumn] next to the workspace instead.
class CalculatorsHome extends ConsumerWidget {
  const CalculatorsHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: ShellLayout.indexPageMaxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Gap.md, Gap.lg, Gap.md, Gap.xs),
              child: Text(
                NavSection.calculators.label(s),
                style: context.type.title,
              ),
            ),
            Expanded(
              child: IndexColumn(
                s: s,
                selectedId: null,
                onSelect: (id) =>
                    ref.read(openCalculatorProvider.notifier).state = id,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
