import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app.dart';
import '../features/calculators/calc_spec.dart';
import '../features/calculators/calculator_screen.dart';
import '../features/calculators/calculators_home.dart';
import '../features/calculators/index_column.dart';
import '../features/journal/journal_screen.dart';
import '../features/scientific/sci_screen.dart';
import '../features/settings/settings_screen.dart';
import '../l10n/strings.dart';
import '../theme/metrics.dart';
import '../theme/tokens.dart';
import 'bottom_nav.dart';
import 'nav_rail.dart';
import 'nav_section.dart';
import 'shell_layout.dart';
import 'workspace.dart';

/// Navigation shell of docs/DESIGN.md section 7, by window width:
///
/// * 1100 and up: rail (176) + index column (232) + workspace;
/// * 840 to 1099: rail + workspace; the index is a page, reached by the text
///   link back to Calculators;
/// * under 840: bottom navigation and one stacked screen.
class AdaptiveShell extends ConsumerWidget {
  const AdaptiveShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final section = ref.watch(navSectionProvider);
    final open = ref.watch(openCalculatorProvider);

    return LayoutBuilder(
      builder: (context, box) {
        final showRail = box.maxWidth >= ShellLayout.railBreakpoint;
        final sideIndex = box.maxWidth >= ShellLayout.indexBreakpoint &&
            section == NavSection.calculators;

        void select(NavSection next) {
          // Tapping Calculators again in a stacked layout returns to the index.
          if (next == NavSection.calculators &&
              section == NavSection.calculators &&
              box.maxWidth < ShellLayout.indexBreakpoint) {
            ref.read(openCalculatorProvider.notifier).state = null;
          }
          ref.read(navSectionProvider.notifier).state = next;
        }

        final Widget workspace;
        if (section == NavSection.settings) {
          workspace = const SettingsScreen(key: ValueKey('settings'));
        } else if (section == NavSection.simulator) {
          // The simulator is one screen (Monte Carlo); it is not in the index
          // of calculators, so there is no link back.
          workspace = const CalculatorScreen(
            key: ValueKey('calc-$monteCarloId'),
            id: monteCarloId,
          );
        } else if (section == NavSection.scientific) {
          workspace = const SciScreen(key: ValueKey('scientific'));
        } else if (section == NavSection.journal) {
          workspace = const JournalScreen(key: ValueKey('journal'));
        } else if (section != NavSection.calculators) {
          workspace = SectionPlaceholder(
            key: ValueKey(section),
            title: section.label(s),
          );
        } else if (sideIndex) {
          final id = open ?? calculatorOrder.first;
          workspace = _calculator(s, id);
        } else if (open == null) {
          workspace = const CalculatorsHome(key: ValueKey('index-page'));
        } else {
          workspace = _calculator(
            s,
            open,
            onBack: () =>
                ref.read(openCalculatorProvider.notifier).state = null,
          );
        }

        // Screen changes are a fade only; none under reduced motion.
        final fade = AnimatedSwitcher(
          duration: Metrics.screenMotion(context),
          layoutBuilder: (current, previous) => Stack(
            fit: StackFit.expand,
            children: [...previous, if (current != null) current],
          ),
          child: workspace,
        );

        if (!showRail) {
          return Scaffold(
            body: SafeArea(child: fade),
            bottomNavigationBar: BottomNav(
              s: s,
              selected: section,
              onSelect: select,
            ),
          );
        }

        final c = context.colors;
        return Scaffold(
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NavRail(s: s, selected: section, onSelect: select),
                if (sideIndex)
                  Container(
                    width: ShellLayout.indexWidth,
                    decoration: BoxDecoration(
                      color: c.surface,
                      border:
                          BorderDirectional(end: BorderSide(color: c.outline)),
                    ),
                    child: IndexColumn(
                      s: s,
                      selectedId: open ?? calculatorOrder.first,
                      onSelect: (id) =>
                          ref.read(openCalculatorProvider.notifier).state = id,
                    ),
                  ),
                Expanded(child: fade),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The screen of calculator [id]: the spec-driven screen when it has a spec,
/// the placeholder for the calculators still to come.
Widget _calculator(S s, String id, {VoidCallback? onBack}) =>
    calcSpecs.containsKey(id)
        ? CalculatorScreen(key: ValueKey('calc-$id'), id: id, onBack: onBack)
        : CalculatorPlaceholder(
            key: ValueKey('calc-$id'),
            s: s,
            id: id,
            onBack: onBack,
          );
