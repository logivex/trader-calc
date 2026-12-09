import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';

/// Where the 2 px accent selection rule of a [NavTarget] sits.
enum NavRule {
  /// At inline-start (rail items, index rows). Mirrors in RTL.
  start,

  /// On the top edge (bottom navigation).
  top,

  /// No rule (text links such as the back link).
  none,
}

/// One text-only tap target of the navigation shell (docs/DESIGN.md section 6:
/// NavRail, BottomNav, IndexRow). The selected state is carried by the accent
/// rule (the accent is close to the text colour, so the rule is the signal);
/// there is no fill, no icon and no indicator shape. Hover is the row tint,
/// focus is a 1 px accent outline drawn 2 px inside the target (the targets
/// sit edge to edge, so an outer ring would be hidden by the next row).
///
/// [builder] draws the content; it receives whether the target is selected so
/// it can pick accent or dim text. Enter and Space activate the target.
class NavTarget extends StatefulWidget {
  const NavTarget({
    super.key,
    required this.semanticLabel,
    required this.selected,
    required this.onTap,
    required this.builder,
    required this.minHeight,
    this.rule = NavRule.start,
    this.hairlineBelow = false,
    this.shrinkWrap = false,
    this.alignment = AlignmentDirectional.centerStart,
  });

  static const surfaceKey = ValueKey<String>('nav-target-surface');
  static const focusKey = ValueKey<String>('nav-target-focus');

  final String semanticLabel;
  final bool selected;
  final VoidCallback onTap;
  final Widget Function(BuildContext context, bool selected) builder;
  final double minHeight;
  final NavRule rule;

  /// 1 px outline hairline under the target (index rows).
  final bool hairlineBelow;

  /// Width follows the content instead of filling the available width.
  final bool shrinkWrap;
  final AlignmentGeometry alignment;

  @override
  State<NavTarget> createState() => _NavTargetState();
}

class _NavTargetState extends State<NavTarget> {
  bool _hover = false;
  bool _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.space) {
      widget.onTap();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ruleSide = BorderSide(
      color: widget.selected ? c.accent : c.clear,
      width: Metrics.rule,
    );
    final below = widget.hairlineBelow
        ? BorderSide(color: c.outline, width: Metrics.hairline)
        : BorderSide.none;
    final Border? border = switch (widget.rule) {
      NavRule.top => Border(top: ruleSide),
      NavRule.none => widget.hairlineBelow ? Border(bottom: below) : null,
      NavRule.start => null,
    };
    final BorderDirectional? borderDirectional = widget.rule == NavRule.start
        ? BorderDirectional(start: ruleSide, bottom: below)
        : null;

    final surface = AnimatedContainer(
      key: NavTarget.surfaceKey,
      duration: Metrics.motion(context),
      curve: Curves.easeOut,
      constraints: BoxConstraints(minHeight: widget.minHeight),
      decoration: BoxDecoration(
        color: _hover ? c.hoverTint : c.clear,
        border: borderDirectional ?? border,
      ),
      child: Align(
        alignment: widget.alignment,
        widthFactor: widget.shrinkWrap ? 1 : null,
        heightFactor: 1,
        child: widget.builder(context, widget.selected),
      ),
    );

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticLabel,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        onKeyEvent: _onKey,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                surface,
                if (_focused)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Padding(
                        padding: const EdgeInsets.all(Metrics.focusGap),
                        child: DecoratedBox(
                          key: NavTarget.focusKey,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: c.accent,
                              width: Metrics.hairline,
                            ),
                            borderRadius: BorderRadius.circular(Radii.sm),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
