import 'package:flutter/material.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';

/// 1 px accent outline with a 2 px offset around [child] (docs/DESIGN.md
/// section 9: focus is always visible). It never changes the layout.
class FocusRing extends StatelessWidget {
  const FocusRing({super.key, required this.visible, required this.child});

  static const ringKey = ValueKey<String>('focus-ring');

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const off = Metrics.focusGap + Metrics.hairline;
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        child,
        if (visible)
          PositionedDirectional(
            top: -off,
            bottom: -off,
            start: -off,
            end: -off,
            child: IgnorePointer(
              child: DecoratedBox(
                key: ringKey,
                decoration: BoxDecoration(
                  border: Border.all(color: c.accent, width: Metrics.hairline),
                  borderRadius: BorderRadius.circular(Radii.sm),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
