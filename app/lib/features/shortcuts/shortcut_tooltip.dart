import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import 'app_commands.dart';

bool get isMacPlatform => defaultTargetPlatform == TargetPlatform.macOS;

/// The shortcut of [command] as a tooltip of [child], on pointer devices.
class ShortcutTooltip extends StatelessWidget {
  const ShortcutTooltip({
    super.key,
    required this.command,
    required this.child,
  });

  final AppCommand command;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Metrics.isTouch(context)) return child;
    final c = context.colors;
    final keys = shortcutKeys(command, mac: isMacPlatform).first;
    return Tooltip(
      // Isolated, so that the keys keep their order in Persian.
      message: '\u2066$keys\u2069',
      waitDuration: Metrics.tooltipDelay,
      decoration: BoxDecoration(
        color: c.surfaceHigh,
        border: Border.all(color: c.outline, width: Metrics.hairline),
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      textStyle: context.type.caption,
      child: child,
    );
  }
}
