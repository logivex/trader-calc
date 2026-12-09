import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'focus_ring.dart';

/// Text button of docs/DESIGN.md section 6: body text, 1 px outline, radius 2,
/// row height, 12 px side padding, hover surfaceHigh.
///
/// It is never disabled, so [onPressed] is required: a button that cannot act
/// explains why when it is used. [filled] (accent fill) is for at most one
/// button per screen. Enter and Space activate it while it has focus.
class TraderTextButton extends StatefulWidget {
  const TraderTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = false,
    this.autofocus = false,
    this.focusNode,
  });

  static const surfaceKey = ValueKey<String>('button-surface');

  final String label;
  final VoidCallback onPressed;
  final bool filled;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  State<TraderTextButton> createState() => _TraderTextButtonState();
}

class _TraderTextButtonState extends State<TraderTextButton> {
  bool _hover = false;
  bool _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.space) {
      widget.onPressed();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final filled = widget.filled;
    final Color fill;
    if (filled) {
      fill = _hover ? Color.lerp(c.accent, c.bg, 0.12)! : c.accent;
    } else {
      fill = _hover ? c.surfaceHigh : c.surfaceHigh.withValues(alpha: 0);
    }
    final textColor = filled ? c.onAccent : c.text;

    return Semantics(
      button: true,
      label: widget.label,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: Focus(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onFocusChange: (f) => setState(() => _focused = f),
        onKeyEvent: _onKey,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: FocusRing(
              visible: _focused,
              child: AnimatedContainer(
                key: TraderTextButton.surfaceKey,
                duration: Metrics.motion(context),
                curve: Curves.easeOut,
                height: Metrics.rowHeight(context),
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Gap.mid, 0, Gap.mid, 0),
                decoration: BoxDecoration(
                  color: fill,
                  border: Border.all(
                    color: filled ? c.accent : c.outline,
                    width: Metrics.hairline,
                  ),
                  borderRadius: BorderRadius.circular(Radii.sm),
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.body.copyWith(color: textColor),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
