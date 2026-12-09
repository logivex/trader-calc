import 'package:flutter/material.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// One row of the Settings screen (docs/DESIGN.md section 6): label and a
/// caption description at inline-start, the control at inline-end, one bottom
/// hairline. No Save button: the control applies its change at once.
///
/// [label] and [description] are already localised. The label column takes
/// the width the control leaves and wraps; the control keeps its own width.
/// Label and control share the alphabetic baseline of their first lines.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.label,
    required this.control,
    this.description,
  });

  final String label;
  final String? description;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final description = this.description;
    return Container(
      constraints: BoxConstraints(minHeight: Metrics.rowHeight(context)),
      padding: const EdgeInsets.symmetric(vertical: Gap.xs),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: c.outline, width: Metrics.hairline),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: type.body.copyWith(color: c.text)),
                if (description != null) Text(description, style: type.caption),
              ],
            ),
          ),
          const SizedBox(width: Gap.md),
          control,
        ],
      ),
    );
  }
}
