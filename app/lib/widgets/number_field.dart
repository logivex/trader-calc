import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:trader_core/trader_core.dart';

import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Number input row of docs/DESIGN.md section 6: a ruled row, not a box.
///
/// Label at inline-start, value at inline-end, optional unit in a 2-character
/// dim slot. All text is passed in already localised ([label], [unit],
/// [placeholder], [invalidText]).
///
/// * The typed text is never rewritten (no formatter, no reformat on blur).
///   The only programmatic edit is Esc, which restores the text the field had
///   when it got focus.
/// * If the text parses (core [parseNumber]) but is not a plain number
///   (`10k`, `5%`, `1,000`, Persian digits, exponent), a dim `= value` echo
///   is shown at the value's inline-start.
/// * The invalid state (warn line plus [invalidText] caption) appears only
///   after blur or Enter, and is cleared as soon as the user types again.
/// * Focus selects all text. Enter moves to the next focusable; when
///   [isLast] it stays and selects all.
class NumberField extends StatefulWidget {
  const NumberField({
    super.key,
    required this.label,
    this.controller,
    this.focusNode,
    this.unit,
    this.placeholder,
    this.invalidText,
    this.onChanged,
    this.isLast = false,
    this.autofocus = false,
  });

  static const rowKey = ValueKey<String>('number-field-row');

  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? unit;

  /// Dim hint shown while empty (for example "optional").
  final String? placeholder;

  /// Caption under the row in the invalid state.
  final String? invalidText;
  final ValueChanged<String>? onChanged;
  final bool isLast;
  final bool autofocus;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

final RegExp _plainNumber = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)$');
const String _echoPrefix = '= ';

({double? value, bool ok}) _tryParse(String text) {
  try {
    return (value: parseNumber(text), ok: true);
  } on FormatException {
    return (value: null, ok: false);
  }
}

class _NumberFieldState extends State<NumberField> {
  late TextEditingController _controller;
  late FocusNode _focus;
  bool _ownsController = false;
  bool _ownsFocus = false;
  bool _hover = false;
  bool _touched = false;
  bool _pointerFocus = false;
  String _valueOnFocus = '';

  @override
  void initState() {
    super.initState();
    _attachController();
    _attachFocus();
  }

  void _attachController() {
    final given = widget.controller;
    _ownsController = given == null;
    _controller = given ?? TextEditingController();
    _controller.addListener(_onText);
  }

  void _detachController() {
    _controller.removeListener(_onText);
    if (_ownsController) _controller.dispose();
  }

  void _attachFocus() {
    final given = widget.focusNode;
    _ownsFocus = given == null;
    _focus = given ?? FocusNode();
    _focus.addListener(_onFocus);
  }

  void _detachFocus() {
    _focus.removeListener(_onFocus);
    if (_ownsFocus) _focus.dispose();
  }

  @override
  void didUpdateWidget(NumberField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      _detachController();
      _attachController();
    }
    if (old.focusNode != widget.focusNode) {
      _detachFocus();
      _attachFocus();
    }
  }

  @override
  void dispose() {
    _detachController();
    _detachFocus();
    super.dispose();
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  void _onFocus() {
    if (_focus.hasFocus) {
      _valueOnFocus = _controller.text;
      _selectAllLater();
    } else {
      _pointerFocus = false;
      _touched = true;
    }
    if (mounted) setState(() {});
  }

  void _selectAll() {
    _controller.selection =
        TextSelection(baseOffset: 0, extentOffset: _controller.text.length);
  }

  void _selectAllLater() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focus.hasFocus) _selectAll();
    });
  }

  void _onPointerDown(PointerDownEvent _) => _pointerFocus = !_focus.hasFocus;

  /// A click that gave the field focus also selects all (the tap would
  /// otherwise place the caret).
  void _onFieldTap() {
    if (_pointerFocus) {
      _pointerFocus = false;
      _selectAll();
    }
  }

  void _onRowTap() {
    _pointerFocus = false;
    if (!_focus.hasFocus) _focus.requestFocus();
    _selectAllLater();
  }

  void _onChanged(String text) {
    _touched = false;
    widget.onChanged?.call(text);
  }

  void _onEditingComplete() {
    setState(() => _touched = true);
    if (widget.isLast) {
      _selectAll();
    } else {
      _focus.nextFocus();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _controller.text != _valueOnFocus) {
      _controller.value = TextEditingValue(
        text: _valueOnFocus,
        selection:
            TextSelection(baseOffset: 0, extentOffset: _valueOnFocus.length),
      );
      setState(() => _touched = false);
      widget.onChanged?.call(_valueOnFocus);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final text = _controller.text;
    final parsed = _tryParse(text);
    final invalid = _touched && !parsed.ok;
    final value = parsed.value;
    final echo = (value != null && !_plainNumber.hasMatch(text.trim()))
        ? '$_echoPrefix${fmtNum(value)}'
        : null;
    final focused = _focus.hasFocus;
    final lineColor = invalid
        ? c.warn
        : focused
            ? c.accent
            : c.outline;
    final fill = focused
        ? c.surfaceHigh
        : _hover
            ? c.hoverTint
            : c.clear;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final valueStyle = type.body.merge(numberStyle);
    final dimFigures = type.caption.merge(numberStyle);

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            widget.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: type.body.copyWith(color: c.textDim),
          ),
        ),
        if (echo != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: Gap.sm),
            child: Text(
              echo,
              maxLines: 1,
              softWrap: false,
              textDirection: TextDirection.ltr,
              style: dimFigures,
            ),
          ),
        const SizedBox(width: Gap.sm),
        SizedBox(
          width: Metrics.valueWidth,
          child: TextSelectionTheme(
            data: TextSelectionThemeData(
              cursorColor: c.accent,
              selectionColor: c.selectionTint,
              selectionHandleColor: c.accent,
            ),
            child: Semantics(
              label: widget.label,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                style: valueStyle,
                // Numbers stay LTR; the value sits at the inline-end, which
                // is the left edge in RTL.
                textDirection: TextDirection.ltr,
                textAlign: rtl ? TextAlign.left : TextAlign.right,
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
                textInputAction:
                    widget.isLast ? TextInputAction.done : TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration.collapsed(
                  hintText: widget.placeholder,
                  hintStyle: type.caption,
                ),
                onChanged: _onChanged,
                onEditingComplete: _onEditingComplete,
                onTap: _onFieldTap,
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: Metrics.unitWidth),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: Gap.xs),
            child: Text(
              widget.unit ?? '',
              maxLines: 1,
              textDirection: TextDirection.ltr,
              style: dimFigures,
            ),
          ),
        ),
      ],
    );

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.text,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: Listener(
              onPointerDown: _onPointerDown,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _onRowTap,
                child: AnimatedContainer(
                  key: NumberField.rowKey,
                  duration: Metrics.motion(context),
                  curve: Curves.easeOut,
                  constraints:
                      BoxConstraints(minHeight: Metrics.rowHeight(context)),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: fill,
                    border: Border(
                      bottom:
                          BorderSide(color: lineColor, width: Metrics.hairline),
                    ),
                  ),
                  child: row,
                ),
              ),
            ),
          ),
          if (invalid && widget.invalidText != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                  top: Gap.xxs, bottom: Gap.xs),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  widget.invalidText!,
                  style: type.caption.copyWith(color: c.warn),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
