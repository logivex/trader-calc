import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../l10n/strings.dart';
import '../../shell/workspace.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';
import 'app_settings.dart';

/// Settings: language and theme (docs/DESIGN.md section 6, SettingRow).
/// Every change applies at once and is saved; there is no Save button.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const languageRowKey = ValueKey<String>('setting-language');
  static const themeRowKey = ValueKey<String>('setting-theme');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final type = context.type;

    return WorkspaceFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.navSettings, style: type.title),
          const SizedBox(height: Gap.xs),
          Text(s.settingsSubtitle, style: type.caption),
          const SizedBox(height: Gap.md),
          SettingRow(
            key: languageRowKey,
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
            key: themeRowKey,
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
        ],
      ),
    );
  }
}
