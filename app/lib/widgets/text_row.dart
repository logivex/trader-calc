import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// The free-text sibling of `NumberField`: a ruled row with the label at
/// inline-start and the text filling the rest. Enter calls [onSubmitted], or
/// moves to the next field when there is none; Esc restores the text the
/// field had when it got focus.
class TextRow extends StatefulWidget {
  const TextRow({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.textDirection,
    this.autofocus = false,
  });

  static const double labelMaxWidth = 160;

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmitted;

  /// Null follows the language.
  final TextDirection? textDirection;
  final bool autofocus;

  @override
  State<TextRow> createState() => _TextRowState();
}

class _TextRowState extends State<TextRow> {
  final FocusNode _focus = FocusNode();
  bool _hover = false;
  String _onFocusText = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _focusChanged() {
    if (_focus.hasFocus) _onFocusText = widget.controller.text;
    if (mounted) setState(() {});
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        widget.controller.text == _onFocusText) {
      return KeyEventResult.ignored;
    }
    widget.controller.text = _onFocusText;
    widget.onChanged(_onFocusText);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final focused = _focus.hasFocus;
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _focus.requestFocus,
          child: AnimatedContainer(
            duration: Metrics.motion(context),
            curve: Curves.easeOut,
            constraints: BoxConstraints(minHeight: Metrics.rowHeight(context)),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: focused
                  ? c.surfaceHigh
                  : _hover
                      ? c.hoverTint
                      : c.clear,
              border: Border(
                bottom: BorderSide(
                  color: focused ? c.accent : c.outline,
                  width: Metrics.hairline,
                ),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: TextRow.labelMaxWidth),
                  child: Text(
                    widget.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: type.body.copyWith(color: c.textDim),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: TextSelectionTheme(
                    data: TextSelectionThemeData(
                      cursorColor: c.accent,
                      selectionColor: c.selectionTint,
                      selectionHandleColor: c.accent,
                    ),
                    child: Semantics(
                      label: widget.label,
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _focus,
                        autofocus: widget.autofocus,
                        style: type.body,
                        textDirection: widget.textDirection,
                        // Physical side: the inline-end of the row, whatever
                        // direction the text itself runs.
                        textAlign: rtl ? TextAlign.left : TextAlign.right,
                        decoration: const InputDecoration.collapsed(
                          hintText: null,
                        ),
                        onChanged: widget.onChanged,
                        onEditingComplete:
                            widget.onSubmitted ?? () => _focus.nextFocus(),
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
