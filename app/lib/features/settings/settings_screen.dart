import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../../app.dart';
import '../../l10n/strings.dart';
import '../../shell/workspace.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import '../calculators/calc_providers.dart';
import '../shortcuts/app_commands.dart';
import '../shortcuts/shortcut_tooltip.dart';
import 'app_settings.dart';

/// Where the Reset all inputs row is: the button, the inline question with
/// its two buttons (no dialog), or the line saying it was done.
enum _ResetStep { idle, confirm, done }

/// Settings: language, theme and the calculator defaults (docs/DESIGN.md
/// section 6, SettingRow and NumberField), and Reset all inputs. Every change
/// applies at once and is saved; there is no Save button.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  static const languageRowKey = ValueKey<String>('setting-language');
  static const themeRowKey = ValueKey<String>('setting-theme');
  static const digitsRowKey = ValueKey<String>('setting-digits');

  /// The Reset all inputs row, in each of its three steps.
  static const resetRowKey = ValueKey<String>('setting-reset');
  static const resetKey = ValueKey<String>('reset-inputs');
  static const resetConfirmKey = ValueKey<String>('reset-confirm');
  static const resetCancelKey = ValueKey<String>('reset-cancel');

  /// Key of the NumberField of a default (`setting-default-fee`, ...).
  static ValueKey<String> defaultFieldKey(CalcDefault key) =>
      ValueKey<String>('setting-default-${key.name}');

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  /// The text of each default field. Like the Python entries they keep what
  /// was typed, also when the text is ignored; they start from the saved
  /// value, shown with `:g` formatting as Python `dflt` does.
  late final Map<CalcDefault, TextEditingController> _fields;

  _ResetStep _resetStep = _ResetStep.idle;
  final FocusNode _resetFocus = FocusNode(debugLabel: 'reset-inputs');

  @override
  void initState() {
    super.initState();
    final saved = ref.read(settingsProvider).defaults;
    _fields = {
      for (final key in CalcDefault.values)
        key: TextEditingController(text: fmtG(key.read(saved))),
    };
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    _resetFocus.dispose();
    super.dispose();
  }

  /// Gives the focus back to the Reset button once it is in the tree again.
  void _focusReset() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _resetFocus.requestFocus();
    });
  }

  void _askReset() => setState(() => _resetStep = _ResetStep.confirm);

  void _cancelReset() {
    setState(() => _resetStep = _ResetStep.idle);
    _focusReset();
  }

  /// Python `App.reset_all`: every calculator back to its defaults, and the
  /// saved inputs with them.
  void _confirmReset() {
    ref.read(resetAllInputsProvider)();
    setState(() => _resetStep = _ResetStep.done);
    _focusReset();
  }

  /// One row of the same look as the others. Asking replaces it with the
  /// question and its two text buttons in place (no dialog); the default
  /// focus is on Cancel.
  Widget _resetRow(S s) {
    if (_resetStep == _ResetStep.confirm) {
      final c = context.colors;
      return Container(
        key: SettingsScreen.resetRowKey,
        constraints: BoxConstraints(minHeight: Metrics.rowHeight(context)),
        padding: const EdgeInsets.symmetric(vertical: Gap.xs),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: c.outline, width: Metrics.hairline),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.resetInputsConfirm,
              style: context.type.body.copyWith(color: c.warn),
            ),
            const SizedBox(height: Gap.xs),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.xs,
              children: [
                TraderTextButton(
                  key: SettingsScreen.resetConfirmKey,
                  label: s.resetConfirm,
                  onPressed: _confirmReset,
                ),
                TraderTextButton(
                  key: SettingsScreen.resetCancelKey,
                  label: s.cancelLabel,
                  autofocus: true,
                  onPressed: _cancelReset,
                ),
              ],
            ),
          ],
        ),
      );
    }
    return SettingRow(
      key: SettingsScreen.resetRowKey,
      label: s.settingsInputs,
      description: _resetStep == _ResetStep.done
          ? s.resetInputsDone
          : s.settingsInputsHint,
      control: TraderTextButton(
        key: SettingsScreen.resetKey,
        label: s.resetInputs,
        focusNode: _resetFocus,
        onPressed: _askReset,
      ),
    );
  }

  /// The shortcut table of docs/DESIGN.md section 9.
  List<Widget> _shortcutRows(S s) {
    final mac = isMacPlatform;
    List<String> keys(CommandKind kind) => shortcutKeys((kind, 0), mac: mac);
    final rows = <(String, List<String>)>[
      (s.cmdPalette, keys(CommandKind.palette)),
      (
        s.shortcutCalculators,
        [
          '${shortcutKeys((CommandKind.calculator, 0), mac: mac).first} …',
          shortcutKeys((CommandKind.calculator, 9), mac: mac).first,
        ],
      ),
      (s.shortcutNext, keys(CommandKind.next)),
      (s.shortcutPrevious, keys(CommandKind.previous)),
      (s.cmdClear, keys(CommandKind.clear)),
      (s.cmdCopy, keys(CommandKind.copy)),
      (s.shortcutSettings, keys(CommandKind.settings)),
      (s.shortcutTab, tabKeyNames(mac: mac)),
      (s.shortcutEnter, enterKeyNames),
      (s.shortcutEsc, escKeyNames),
      (s.shortcutHistory, historyKeyNames),
    ];
    return [
      for (final (label, shown) in rows)
        SettingRow(
          label: label,
          control: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final key in shown)
                Text(
                  key,
                  textDirection: TextDirection.ltr,
                  style: context.type.caption,
                ),
            ],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final type = context.type;
    final fields = <(CalcDefault, String, String)>[
      (CalcDefault.fee, s.defaultFee, '%'),
      (CalcDefault.lev, s.defaultLev, 'x'),
      (CalcDefault.risk, s.defaultRisk, '%'),
      (CalcDefault.mmr, s.defaultMmr, '%'),
    ];

    return WorkspaceFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.navSettings, style: type.title),
          const SizedBox(height: Gap.xs),
          Text(s.settingsSubtitle, style: type.caption),
          const SizedBox(height: Gap.md),
          SettingRow(
            key: SettingsScreen.languageRowKey,
            label: s.settingsLanguage,
            description: s.settingsLanguageHint,
            control: SegmentedChoice<AppLanguage>(
              options: const [
                SegmentOption(
                  value: AppLanguage.en,
                  label: S.languageNameEn,
                ),
                SegmentOption(
                  value: AppLanguage.fa,
                  label: S.languageNameFa,
                ),
              ],
              value: settings.language,
              onChanged: controller.setLanguage,
            ),
          ),
          SettingRow(
            key: SettingsScreen.themeRowKey,
            label: s.settingsTheme,
            description: s.settingsThemeHint,
            control: SegmentedChoice<AppTheme>(
              options: [
                SegmentOption(value: AppTheme.dark, label: s.themeDark),
                SegmentOption(value: AppTheme.light, label: s.themeLight),
              ],
              value: settings.theme,
              onChanged: controller.setTheme,
            ),
          ),
          SettingRow(
            key: SettingsScreen.digitsRowKey,
            label: s.settingsDigits,
            description: s.settingsDigitsHint,
            control: SegmentedChoice<bool>(
              options: [
                SegmentOption(value: false, label: s.digitsOff),
                SegmentOption(value: true, label: s.digitsOn),
              ],
              value: settings.persianDigits,
              onChanged: controller.setPersianDigits,
            ),
          ),
          const SizedBox(height: Gap.lg),
          Text(s.settingsDefaults, style: type.caption),
          for (var i = 0; i < fields.length; i++)
            NumberField(
              key: SettingsScreen.defaultFieldKey(fields[i].$1),
              label: fields[i].$2,
              unit: fields[i].$3,
              controller: _fields[fields[i].$1],
              invalidText: s.settingsDefaultInvalid,
              isLast: i == fields.length - 1,
              onChanged: (text) => controller.setDefault(fields[i].$1, text),
            ),
          const SizedBox(height: Gap.xs),
          Text(s.settingsDefaultsHint, style: type.caption),
          const SizedBox(height: Gap.lg),
          _resetRow(s),
          const SizedBox(height: Gap.lg),
          Text(s.shortcutsTitle, style: type.caption),
          ..._shortcutRows(s),
        ],
      ),
    );
  }
}
