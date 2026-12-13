import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../l10n/strings.dart';
import '../../shell/workspace.dart';
import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/focus_ring.dart';
import '../../widgets/widgets.dart';
import '../calculators/calc_layout.dart';
import '../shortcuts/app_commands.dart';
import '../shortcuts/shortcut_tooltip.dart';
import 'sci_controller.dart';
import 'sci_history_view.dart';
import 'sci_keypad.dart';
import 'sci_keys.dart';

/// The scientific calculator screen (Python `CalcPage`): the display (status
/// row, expression, live value), the keypad and the history, on top of
/// [sciProvider].
///
/// The expression and the keypad are always left to right, also in Persian
/// (docs/DESIGN.md section 10: the inside of a number does not mirror); the
/// header, the history header and the order of the two panes follow the
/// language.
///
/// Keyboard (Python `on_key`, `recall`, `eq`; docs/DESIGN.md section 9), in
/// the expression field: Enter evaluates, Up and Down recall the history,
/// Esc clears. Typing over a shown result starts a new expression.
class SciScreen extends ConsumerStatefulWidget {
  const SciScreen({super.key});

  static const fieldKey = ValueKey<String>('sci-expression');
  static const resultKey = ValueKey<String>('sci-result');
  static const copyKey = ValueKey<String>('sci-copy');
  static const memoryKey = ValueKey<String>('sci-memory');
  static const degKey = ValueKey<String>('sci-deg');
  static const invKey = ValueKey<String>('sci-inv');
  static const keypadKey = ValueKey<String>('sci-keypad');
  static const historyKey = ValueKey<String>('sci-history');

  @override
  ConsumerState<SciScreen> createState() => _SciScreenState();
}

/// What the Copy result button says for a moment after it is used.
enum _CopyMark { none, copied, nothing }

class _SciScreenState extends ConsumerState<SciScreen>
    implements CommandTarget {
  late final CommandTargets _targets;
  late final TextEditingController _text;
  final FocusNode _focus = FocusNode();
  Timer? _copiedTimer;
  _CopyMark _mark = _CopyMark.none;

  /// True while the controller is being set from the state, so that the
  /// change does not go back to the state.
  bool _pushing = false;

  SciController get _calc => ref.read(sciProvider.notifier);

  @override
  void initState() {
    super.initState();
    _targets = ref.read(commandTargetsProvider)..attach(this);
    final state = ref.read(sciProvider);
    _text = TextEditingController.fromValue(_valueOf(state));
    _text.addListener(_onText);
    _focus.addListener(_onFocus);
  }

  @override
  void dispose() {
    _targets.detach(this);
    _copiedTimer?.cancel();
    _text.removeListener(_onText);
    _focus.removeListener(_onFocus);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  TextEditingValue _valueOf(SciState state) => TextEditingValue(
        text: state.text,
        selection: TextSelection.collapsed(
          offset: state.cursor.clamp(0, state.text.length),
        ),
      );

  void _onFocus() {
    if (mounted) setState(() {});
  }

  /// The field changed by itself (typing, paste, cut, a moved caret): tell
  /// the calculator, which may rewrite it (typing over a result).
  void _onText() {
    if (_pushing) return;
    final selection = _text.selection;
    _calc.edited(_text.text, selection.isValid ? selection.extentOffset : -1);
  }

  /// The calculator changed the expression (keypad, recall, history, AC,
  /// Reset all): show it, unless the field already shows it.
  void _push(SciState next) {
    final selection = _text.selection;
    if (_text.text == next.text &&
        selection.isValid &&
        selection.extentOffset == next.cursor) {
      return;
    }
    _pushing = true;
    _text.value = _valueOf(next);
    _pushing = false;
  }

  /// The calculator is used from the mouse or a finger: the field keeps the
  /// focus, as in Python (`entry.focus_set()` after every key).
  void _refocus() => _focus.requestFocus();

  void _press(SciKey key) {
    pressSciKey(_calc, key);
    _refocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyDownEvent) _calc.evaluate();
      return KeyEventResult.handled;
    }
    if (!keyboard.isShiftPressed) {
      if (k == LogicalKeyboardKey.arrowUp) {
        _calc.recall(-1);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowDown) {
        _calc.recall(1);
        return KeyEventResult.handled;
      }
    }
    if (k == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      _calc.clear();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _copy() {
    final text = ref.read(sciProvider).copyText;
    if (text != null) unawaited(Clipboard.setData(ClipboardData(text: text)));
    _copiedTimer?.cancel();
    setState(() {
      _mark = text == null ? _CopyMark.nothing : _CopyMark.copied;
      _copiedTimer = Timer(Metrics.copiedMark, () {
        if (mounted) setState(() => _mark = _CopyMark.none);
      });
    });
    _refocus();
  }

  /// Python `CalcPage.clear` is AC.
  @override
  void clearCommand() => _calc.clear();

  @override
  void copyCommand() => _copy();

  // ---- display

  Widget _statusRow(SciState state) {
    final c = context.colors;
    final type = context.type;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Wrap(
        spacing: Gap.md,
        runSpacing: Gap.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedChoice<bool>(
            key: SciScreen.degKey,
            options: const [
              SegmentOption<bool>(value: true, label: sciDegLabel),
              SegmentOption<bool>(value: false, label: sciRadLabel),
            ],
            value: state.deg,
            onChanged: (deg) {
              if (deg != ref.read(sciProvider).deg) _calc.toggleDeg();
              _refocus();
            },
          ),
          _TextToggle(
            key: SciScreen.invKey,
            label: sciInvLabel,
            on: state.inv,
            onTap: () {
              _calc.toggleInv();
              _refocus();
            },
          ),
          if (state.memoryText != null)
            Text(
              sciMemoryLabel(state.memoryText!),
              key: SciScreen.memoryKey,
              style: type.caption.merge(numberStyle).copyWith(color: c.text),
            ),
        ],
      ),
    );
  }

  Widget _expressionField(S s) {
    final c = context.colors;
    final type = context.type;
    final focused = _focus.hasFocus;
    final touch = Metrics.isTouch(context);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: AnimatedContainer(
        duration: Metrics.motion(context),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: Gap.sm),
        decoration: BoxDecoration(
          color: focused ? c.surfaceHigh : c.clear,
          border: Border(
            bottom: BorderSide(
              color: focused ? c.accent : c.outline,
              width: Metrics.hairline,
            ),
          ),
        ),
        child: TextSelectionTheme(
          data: TextSelectionThemeData(
            cursorColor: c.accent,
            selectionColor: c.selectionTint,
            selectionHandleColor: c.accent,
          ),
          child: Semantics(
            label: s.sciExpression,
            child: TextField(
              key: SciScreen.fieldKey,
              controller: _text,
              focusNode: _focus,
              autofocus: true,
              maxLines: 1,
              style: type.title.merge(numberStyle),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              // On a touch device the keypad is the input: no soft keyboard
              // over it. A hardware keyboard and paste still work.
              keyboardType: touch ? TextInputType.none : TextInputType.text,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration.collapsed(hintText: null),
              onEditingComplete: _calc.evaluate,
            ),
          ),
        ),
      ),
    );
  }

  /// The line under the expression: the live value (dim) or the result of
  /// Enter (accent), at the size of the hero figure of a calculator; an error
  /// is a warn caption (docs/DESIGN.md C4: input problems are warn).
  Widget _resultLine(S s, SciResult result, TextDirection language) {
    final c = context.colors;
    final type = context.type;
    final base = Metrics.isTouch(context) ? type.displayCompact : type.display;
    final height =
        MediaQuery.textScalerOf(context).scale(base.fontSize!) * base.height!;
    final Widget child;
    switch (result.kind) {
      case SciResultKind.none:
        child = const SizedBox.shrink();
      case SciResultKind.preview || SciResultKind.value:
        final color = result.kind == SciResultKind.value ? c.accent : c.textDim;
        child = LayoutBuilder(
          builder: (context, box) {
            final text = plainDisplay(result.text);
            final width = _textWidth(context, text, base);
            // Never truncated: the figure shrinks to 20 px at the most
            // (docs/DESIGN.md section 4, rule 4), like the hero figure.
            final size = width <= box.maxWidth
                ? base.fontSize!
                : math.max(
                    Metrics.heroMinSize,
                    (base.fontSize! * box.maxWidth / width).floorToDouble(),
                  );
            return Align(
              alignment: Alignment.centerRight,
              child: Text(
                text,
                key: SciScreen.resultKey,
                maxLines: 1,
                softWrap: false,
                textDirection: TextDirection.ltr,
                style: base.copyWith(color: color, fontSize: size),
              ),
            );
          },
        );
      case SciResultKind.error:
        child = Align(
          alignment: Alignment.centerRight,
          child: Semantics(
            liveRegion: true,
            child: Text(
              s.calcError(result.text),
              key: SciScreen.resultKey,
              // A Persian sentence keeps the direction of the language even
              // though the display around it is left to right.
              textDirection: language,
              textAlign: TextAlign.right,
              style: type.caption.copyWith(color: c.warn),
            ),
          ),
        );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: child,
    );
  }

  double _textWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _calcPane(S s, SciState state, TextDirection language) {
    return Column(
      key: SciScreen.keypadKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _statusRow(state),
        const SizedBox(height: Gap.sm),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _expressionField(s),
              const SizedBox(height: Gap.xs),
              _resultLine(s, state.result, language),
              const SizedBox(height: Gap.sm),
            ],
          ),
        ),
        SciKeypad(s: s, inv: state.inv, onKey: _press),
      ],
    );
  }

  Widget _historyPane(S s, SciState state) {
    return SciHistoryView(
      key: SciScreen.historyKey,
      s: s,
      records: state.shownHistory,
      onExpression: (record) {
        _calc.loadExpression(record);
        _refocus();
      },
      onResult: (record) {
        _calc.insertResult(record);
        _refocus();
      },
      onClear: () {
        _calc.clearHistory();
        _refocus();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final state = ref.watch(sciProvider);
    ref.listen<SciState>(sciProvider, (_, next) => _push(next));
    final type = context.type;
    final language = Directionality.of(context);

    final copyLabel = switch (_mark) {
      _CopyMark.none => s.copyResult,
      _CopyMark.copied => s.copiedLabel,
      _CopyMark.nothing => s.sciNothingToCopy,
    };
    final copy = ShortcutTooltip(
      command: (CommandKind.copy, 0),
      child: TraderTextButton(
        key: SciScreen.copyKey,
        label: copyLabel,
        onPressed: _copy,
      ),
    );

    // Taps on the keys and the history must not take the focus away from the
    // expression field: they count as inside the field.
    return TextFieldTapRegion(
      child: WorkspaceFrame(
        child: LayoutBuilder(
          builder: (context, box) {
            // The workspace adds an outer padding of Gap.lg on both sides.
            final wide = box.maxWidth + 2 * Gap.lg >= CalcLayout.twoColumnFrom;
            final titleBlock = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.navScientific, style: type.title),
                const SizedBox(height: Gap.xs),
                Text(s.sciSubtitle, style: type.caption),
              ],
            );
            final header = wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: titleBlock),
                      const SizedBox(width: Gap.md),
                      copy,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      titleBlock,
                      const SizedBox(height: Gap.sm),
                      copy,
                    ],
                  );

            final Widget panes;
            if (wide) {
              final room = box.maxWidth - CalcLayout.gutter;
              panes = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: math.min(Metrics.sciCalcMaxWidth, room * 3 / 5),
                    child: _calcPane(s, state, language),
                  ),
                  const SizedBox(width: CalcLayout.gutter),
                  SizedBox(
                    width: math.min(Metrics.sciHistoryMaxWidth, room * 2 / 5),
                    child: _historyPane(s, state),
                  ),
                ],
              );
            } else {
              panes = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _calcPane(s, state, language),
                  const SizedBox(height: Gap.lg),
                  _historyPane(s, state),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [header, const SizedBox(height: Gap.lg), panes],
            );
          },
        ),
      ),
    );
  }
}

/// A text switch (INV): accent text with a 1 px accent underline when on,
/// dim text when off; focus outline like the other controls. Enter and Space
/// switch it.
class _TextToggle extends StatefulWidget {
  const _TextToggle({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  State<_TextToggle> createState() => _TextToggleState();
}

class _TextToggleState extends State<_TextToggle> {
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
    final type = context.type;
    return Semantics(
      button: true,
      toggled: widget.on,
      label: widget.label,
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
            child: SizedBox(
              height: Metrics.rowHeight(context),
              child: Center(
                child: FocusRing(
                  visible: _focused,
                  child: AnimatedContainer(
                    duration: Metrics.motion(context),
                    curve: Curves.easeOut,
                    padding: const EdgeInsetsDirectional.fromSTEB(
                        Gap.xs, 0, Gap.xs, 0),
                    decoration: BoxDecoration(
                      color: _hover ? c.hoverTint : c.clear,
                      borderRadius: BorderRadius.circular(Radii.sm),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: widget.on
                                ? c.accent
                                : c.accent.withValues(alpha: 0),
                            width: Metrics.hairline,
                          ),
                        ),
                      ),
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        style: type.body.copyWith(
                          color: widget.on ? c.accent : c.textDim,
                        ),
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
}
