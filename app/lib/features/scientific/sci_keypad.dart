import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import 'sci_keys.dart';

/// The 8 x 5 keypad of the scientific calculator (Python `KEYS`).
///
/// A ruled grid in the style of docs/DESIGN.md: hairlines between the keys,
/// no boxes, no fills; only the equals key is filled (the one filled control
/// of the screen). The keypad is always left to right, also in Persian: its
/// keys are notation, like the digits on them. Keys are not focus stops (as
/// in Python, `takefocus=0`): the expression field keeps the focus and the
/// keyboard types into it.
class SciKeypad extends StatelessWidget {
  const SciKeypad({
    super.key,
    required this.s,
    required this.inv,
    required this.onKey,
  });

  final S s;

  /// INV is on: the function keys show their inverses.
  final bool inv;
  final ValueChanged<SciKey> onKey;

  static Key keyOf(String id) => ValueKey<String>('sci-key-$id');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final line = Container(width: Metrics.hairline, color: c.outline);
    final rule = Container(height: Metrics.hairline, color: c.outline);
    final height = Metrics.sciKeyHeight(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var r = 0; r < sciKeyRows.length; r++) ...[
            if (r > 0) rule,
            SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < sciKeyRows[r].length; i++) ...[
                    if (i > 0) line,
                    Expanded(
                      child: _KeyCell(
                        key: keyOf(sciKeyRows[r][i].id),
                        sciKey: sciKeyRows[r][i],
                        caption: sciKeyRows[r][i].captionFor(inv: inv),
                        semanticLabel: _semanticLabel(sciKeyRows[r][i], inv),
                        onTap: () => onKey(sciKeyRows[r][i]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// What a screen reader says: the caption, except for the three keys whose
  /// caption is only a symbol.
  String _semanticLabel(SciKey key, bool inv) => switch (key.action) {
        SciKeyAction.backspace => s.sciBackspace,
        SciKeyAction.clear => s.clearInputs,
        SciKeyAction.evaluate => s.sciEquals,
        _ => key.captionFor(inv: inv),
      };
}

class _KeyCell extends StatefulWidget {
  const _KeyCell({
    super.key,
    required this.sciKey,
    required this.caption,
    required this.semanticLabel,
    required this.onTap,
  });

  final SciKey sciKey;
  final String caption;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  State<_KeyCell> createState() => _KeyCellState();
}

class _KeyCellState extends State<_KeyCell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final kind = widget.sciKey.kind;
    final filled = kind == SciKeyKind.equals;

    // Digits, operators and equals are the keys you aim at: title size.
    final bool large = kind == SciKeyKind.number ||
        kind == SciKeyKind.operator ||
        kind == SciKeyKind.equals;
    final TextStyle style = (large ? type.title : type.body).merge(numberStyle);
    final Color color = switch (kind) {
      SciKeyKind.equals => c.onAccent,
      SciKeyKind.operator => c.accent,
      SciKeyKind.number || SciKeyKind.clear => c.text,
      SciKeyKind.function || SciKeyKind.memory => c.textDim,
    };
    final Color fill = filled
        ? (_hover ? Color.lerp(c.accent, c.bg, 0.12)! : c.accent)
        : (_hover ? c.hoverTint : c.clear);

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Metrics.motion(context),
            curve: Curves.easeOut,
            color: fill,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: Gap.xxs),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                widget.caption,
                maxLines: 1,
                softWrap: false,
                textDirection: TextDirection.ltr,
                style: style.copyWith(color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
