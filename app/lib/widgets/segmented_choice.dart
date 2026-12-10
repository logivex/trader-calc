import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'focus_ring.dart';

/// One option of a [SegmentedChoice]; [label] is already localised.
class SegmentOption<T> {
  const SegmentOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Text options separated by a dim slash (docs/DESIGN.md section 6).
///
/// Selected: accent text plus a 1 px accent underline; others textDim. No
/// fill, no pill. The group is one Tab stop. Arrow keys move the focus
/// outline between options (Left/Right follow the visual order, so they swap
/// in RTL; Up/Down go to the previous/next option); Space or Enter selects the
/// option under the outline; a click or tap selects directly.
class SegmentedChoice<T> extends StatefulWidget {
  const SegmentedChoice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.autofocus = false,
    this.focusNode,
  }) : assert(options.length > 0);

  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool autofocus;
  final FocusNode? focusNode;

  static Key underlineKey(int index) => ValueKey('segment-underline-$index');

  @override
  State<SegmentedChoice<T>> createState() => _SegmentedChoiceState<T>();
}

class _SegmentedChoiceState<T> extends State<SegmentedChoice<T>> {
  int _cursor = 0;
  bool _focused = false;
  int? _hover;

  int get _selected {
    final i = widget.options.indexWhere((o) => o.value == widget.value);
    return i < 0 ? 0 : i;
  }

  @override
  void initState() {
    super.initState();
    _cursor = _selected;
  }

  @override
  void didUpdateWidget(SegmentedChoice<T> old) {
    super.didUpdateWidget(old);
    if (!_focused || _cursor >= widget.options.length) _cursor = _selected;
  }

  void _choose(int i) {
    setState(() => _cursor = i);
    widget.onChanged(widget.options[i].value);
  }

  void _move(int delta) {
    final next = (_cursor + delta).clamp(0, widget.options.length - 1);
    if (next != _cursor) setState(() => _cursor = next);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final k = event.logicalKey;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    int? delta;
    if (k == LogicalKeyboardKey.arrowRight) {
      delta = rtl ? -1 : 1;
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      delta = rtl ? 1 : -1;
    } else if (k == LogicalKeyboardKey.arrowDown) {
      delta = 1;
    } else if (k == LogicalKeyboardKey.arrowUp) {
      delta = -1;
    }
    if (delta != null) {
      _move(delta);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.numpadEnter ||
            k == LogicalKeyboardKey.space)) {
      _choose(_cursor);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _option(BuildContext context, int i) {
    final c = context.colors;
    final type = context.type;
    final selected = i == _selected;
    final label = widget.options[i].label;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = i),
      onExit: (_) {
        if (_hover == i) setState(() => _hover = null);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _choose(i),
        child: Semantics(
          button: true,
          selected: selected,
          inMutuallyExclusiveGroup: true,
          label: label,
          onTap: () => _choose(i),
          excludeSemantics: true,
          child: SizedBox(
            height: Metrics.rowHeight(context),
            child: Center(
              child: FocusRing(
                visible: _focused && i == _cursor,
                child: AnimatedContainer(
                  duration: Metrics.motion(context),
                  curve: Curves.easeOut,
                  padding: const EdgeInsetsDirectional.fromSTEB(
                      Gap.xs, 0, Gap.xs, 0),
                  decoration: BoxDecoration(
                    color: _hover == i ? c.hoverTint : c.clear,
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                  child: DecoratedBox(
                    key: SegmentedChoice.underlineKey(i),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: selected
                              ? c.accent
                              : c.accent.withValues(alpha: 0),
                          width: Metrics.hairline,
                        ),
                      ),
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      style: type.body.copyWith(
                        color: selected ? c.accent : c.textDim,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final last = widget.options.length - 1;
    // Each option travels with the slash that follows it, so when the group
    // is wider than its space (long labels, a narrow pane) the options
    // wrap to a new line instead of overflowing; a line never starts with a
    // lone slash.
    final children = <Widget>[
      for (var i = 0; i <= last; i++)
        if (i == last)
          _option(context, i)
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _option(context, i),
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                      Gap.xxs, 0, Gap.xxs, 0),
                  child: Text('/', style: type.caption),
                ),
              ),
            ],
          ),
    ];
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Focus(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onFocusChange: (f) => setState(() {
          _focused = f;
          if (f) _cursor = _selected;
        }),
        onKeyEvent: _onKey,
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      ),
    );
  }
}
