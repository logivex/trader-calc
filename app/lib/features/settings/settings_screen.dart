import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trader_core/trader_core.dart';

import '../../app.dart';
import '../../l10n/strings.dart';
import '../../shell/workspace.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import 'app_settings.dart';

/// Settings: language, theme and the calculator defaults (docs/DESIGN.md
/// section 6, SettingRow and NumberField). Every change applies at once and
/// is saved; there is no Save button.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  static const languageRowKey = ValueKey<String>('setting-language');
  static const themeRowKey = ValueKey<String>('setting-theme');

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
    super.dispose();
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
        ],
      ),
    );
  }
}
