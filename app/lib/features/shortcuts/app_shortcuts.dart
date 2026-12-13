import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../l10n/strings.dart';
import '../../shell/nav_section.dart';
import '../../shell/shell_layout.dart';
import '../../theme/tokens.dart';
import '../calculators/calc_spec.dart';
import '../calculators/calculators_home.dart';
import '../settings/app_settings.dart';
import 'app_commands.dart';
import 'command_palette.dart';
import 'shortcut_tooltip.dart';

/// Listens for the shortcuts of the whole window, wherever the focus is, and
/// opens the command palette. It does nothing while a dialog is open.
class AppShortcuts extends ConsumerStatefulWidget {
  const AppShortcuts({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppShortcuts> createState() => _AppShortcutsState();
}

class _AppShortcutsState extends ConsumerState<AppShortcuts> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final keyboard = HardwareKeyboard.instance;
    final command = commandForKey(
      event.logicalKey,
      control: keyboard.isControlPressed,
      meta: keyboard.isMetaPressed,
      shift: keyboard.isShiftPressed,
      alt: keyboard.isAltPressed,
      mac: isMacPlatform,
    );
    if (command == null) return false;
    _run(command);
    return true;
  }

  void _run(AppCommand command) {
    switch (command.$1) {
      case CommandKind.palette:
        _openPalette();
      case CommandKind.calculator:
        _openCalculator(calculatorOrder[command.$2]);
      case CommandKind.next:
        _step(1);
      case CommandKind.previous:
        _step(-1);
      case CommandKind.clear:
        ref.read(commandTargetsProvider).current?.clearCommand();
      case CommandKind.copy:
        ref.read(commandTargetsProvider).current?.copyCommand();
      case CommandKind.settings:
        _openSection(NavSection.settings);
    }
  }

  void _openCalculator(String id) {
    ref.read(openCalculatorProvider.notifier).state = id;
    ref.read(navSectionProvider.notifier).state = NavSection.calculators;
  }

  void _step(int by) {
    final current = ref.read(openCalculatorProvider) ?? calculatorOrder.first;
    final next = calculatorOrder.indexOf(current) + by;
    _openCalculator(calculatorOrder[next % calculatorOrder.length]);
  }

  void _openSection(NavSection section) {
    // Below the index column, "Calculators" means the index page.
    if (section == NavSection.calculators &&
        MediaQuery.sizeOf(context).width < ShellLayout.indexBreakpoint) {
      ref.read(openCalculatorProvider.notifier).state = null;
    }
    ref.read(navSectionProvider.notifier).state = section;
  }

  /// Python `App.open_palette`, without pin on top.
  List<PaletteItem> _items(S s) {
    String hint(AppCommand command) =>
        shortcutKeys(command, mac: isMacPlatform).first;
    return [
      for (var i = 0; i < calculatorOrder.length; i++)
        (
          label: s.cmdGoTo(s.calcTitle(calculatorOrder[i])),
          hint: i < 10 ? hint((CommandKind.calculator, i)) : '',
          run: () => _openCalculator(calculatorOrder[i]),
        ),
      for (final section in NavSection.values)
        (
          // The simulator is the Monte Carlo screen: findable by both names.
          label: s.cmdGoTo(section == NavSection.simulator
              ? '${section.label(s)} (${s.calcTitle(monteCarloId)})'
              : section.label(s)),
          hint: section == NavSection.settings
              ? hint((CommandKind.settings, 0))
              : '',
          run: () => _openSection(section),
        ),
      for (final theme in AppTheme.values)
        (
          label:
              s.cmdTheme(theme == AppTheme.dark ? s.themeDark : s.themeLight),
          hint: '',
          run: () => ref.read(settingsProvider.notifier).setTheme(theme),
        ),
      (
        label: s.cmdClear,
        hint: hint((CommandKind.clear, 0)),
        run: () => _run((CommandKind.clear, 0)),
      ),
      (
        label: s.cmdCopy,
        hint: hint((CommandKind.copy, 0)),
        run: () => _run((CommandKind.copy, 0)),
      ),
    ];
  }

  Future<void> _openPalette() async {
    final s = ref.read(stringsProvider);
    final items = _items(s);
    final action = await showGeneralDialog<VoidCallback>(
      context: context,
      barrierDismissible: true,
      barrierLabel: s.cmdPalette,
      barrierColor: context.colors.bg.withValues(alpha: 0.6),
      transitionDuration: Duration.zero,
      pageBuilder: (context, a, b) =>
          CommandPalette(hint: s.paletteHint, items: items),
    );
    if (mounted) action?.call();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
