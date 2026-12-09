import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/strings.dart';

/// The five top-level sections, in navigation order. Settings is pinned to
/// the bottom of the rail.
enum NavSection {
  calculators,
  scientific,
  simulator,
  journal,
  settings;

  /// Full label (rail, page titles).
  String label(S s) => switch (this) {
        calculators => s.navCalculators,
        scientific => s.navScientific,
        simulator => s.navSimulator,
        journal => s.navJournal,
        settings => s.navSettings,
      };

  /// Short label for the bottom navigation.
  String shortLabel(S s) => switch (this) {
        calculators => s.navShortCalculators,
        scientific => s.navShortScientific,
        simulator => s.navShortSimulator,
        journal => s.navShortJournal,
        settings => s.navShortSettings,
      };
}

/// Selected section.
final navSectionProvider =
    StateProvider<NavSection>((ref) => NavSection.calculators);

/// Calculator open in the workspace, by core id. `null` means none yet: the
/// stacked layouts (under 1100 px) then show the index page, the wide layout
/// shows the first calculator of the index.
final openCalculatorProvider = StateProvider<String?>((ref) => null);
