import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:trader_core/trader_core.dart';

import '../l10n/persian_digits.dart';
import '../l10n/strings.dart';
import '../theme/metrics.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'digit_style.dart';
import 'number_parts.dart';

/// A core cell ready to show: [core] is what gets copied, [words] is the
/// localised text of a word cell (null for plain numbers).
class ResultValue {
  const ResultValue(this.core, this.tone, {this.words});

  factory ResultValue.of(S s, Cell cell) => ResultValue(
        cell.text,
        cell.tone,
        words: cell.msg == null ? null : s.cellText(cell),
      );

  final String core;
  final Tone tone;
  final String? words;

  NumberParts? get parts => words == null ? NumberParts.tryParse(core) : null;

  /// [parts] as they are drawn: with Persian digits when [persian] is true.
  NumberParts? partsFor(bool persian) {
    final p = parts;
    return p == null || !persian ? p : p.persian();
  }
}

double _width(BuildContext context, String text, TextStyle style) {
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

TextStyle _valueStyle(BuildContext context) =>
    context.type.body.merge(numberStyle);

/// Shared decimal alignment for the rows of one results pane. [values] are the
/// values of those rows (not the hero).
class DecimalColumn extends StatelessWidget {
  const DecimalColumn({super.key, required this.values, required this.child});

  final List<ResultValue> values;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = _valueStyle(context);
    final persian = DigitStyle.persianOf(context);
    var head = 0.0;
    var fraction = 0.0;
    for (final v in values) {
      final p = v.partsFor(persian);
      if (p == null) continue;
      head = math.max(head, _width(context, p.head, style));
      fraction = math.max(fraction, _width(context, p.fraction, style));
    }
    // Cap: 8 decimals plus the point.
    const cap = '.00000000';
    fraction = math.min(
      fraction,
      _width(context, persian ? persianNumber(cap) : cap, style),
    );
    return _Slots(head: head, fraction: fraction, child: child);
  }
}

class _Slots extends InheritedWidget {
  const _Slots({
    required this.head,
    required this.fraction,
    required super.child,
  });

  final double head;
  final double fraction;

  @override
  bool updateShouldNotify(_Slots old) =>
      head != old.head || fraction != old.fraction;
}

/// Click to copy the core text. [builder] draws the content and receives
/// whether the "copied" underline is showing. No toast.
class _CopyTarget extends StatefulWidget {
  const _CopyTarget({
    required this.text,
    required this.semanticLabel,
    required this.builder,
  });

  final String? text;
  final String semanticLabel;
  final Widget Function(bool copied) builder;

  @override
  State<_CopyTarget> createState() => _CopyTargetState();
}

class _CopyTargetState extends State<_CopyTarget> {
  Timer? _timer;
  bool _hover = false;

  bool get _copied => _timer != null;

  void _copy() {
    unawaited(Clipboard.setData(ClipboardData(text: widget.text!)));
    _timer?.cancel();
    setState(() {
      _timer = Timer(Metrics.copiedMark, () => setState(() => _timer = null));
    });
  }

  @override
  void didUpdateWidget(_CopyTarget old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final onTap = widget.text == null ? null : _copy;
    return Semantics(
      button: onTap != null,
      label: widget.semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ColoredBox(
            color: _hover ? c.hoverTint : c.clear,
            child: widget.builder(_copied),
          ),
        ),
      ),
    );
  }
}

Widget _underline(BuildContext context, bool copied, Widget child) {
  final c = context.colors;
  return DecoratedBox(
    key: ResultRow.underlineKey,
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(
          color: copied ? c.accent : c.clear,
          width: Metrics.hairline,
        ),
      ),
    ),
    child: child,
  );
}

/// Label at inline-start, value at inline-end, bottom hairline. A null [value]
/// is the empty state. Tone colour only when [emphasized] (DESIGN.md C1).
class ResultRow extends StatelessWidget {
  const ResultRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  static const underlineKey = ValueKey<String>('copied-underline');

  final String label;
  final ResultValue? value;
  final bool emphasized;

  Widget _value(BuildContext context, double maxWidth) {
    final c = context.colors;
    final style = _valueStyle(context);
    final v = value;
    final color = v == null || v.core == '-'
        ? c.textDim
        : emphasized
            ? c.tone(v.tone)
            : c.text;
    final slots = context.dependOnInheritedWidgetOfExactType<_Slots>();
    final p = v?.partsFor(DigitStyle.persianOf(context));
    final suffixSlot = _width(context, '00', style);
    final fraction = slots?.fraction ?? 0.0;
    final split = p != null &&
            _width(context, p.head, style) +
                    math.max(fraction, _width(context, p.fraction, style)) +
                    suffixSlot <=
                maxWidth
        ? p
        : null;

    Widget part(String text, Color color) => Text(
          text,
          textDirection: TextDirection.ltr,
          style: style.copyWith(color: color),
        );

    final Widget content;
    if (split != null) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          part(split.head, color),
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: fraction),
            child: part(split.fraction, color),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: suffixSlot),
            child: part(split.suffix, c.textDim),
          ),
        ],
      );
    } else {
      // Words, nan, inf, exponents, dashes, and numbers too wide for the
      // slots: plain text that wraps and is never truncated.
      final words = v?.words;
      content = Text(
        words != null
            ? context.digits(words)
            : v == null
                ? emptyDash
                : p?.display ?? context.digits(plainDisplay(v.core)),
        textAlign: TextAlign.right,
        textDirection: words == null ? TextDirection.ltr : null,
        style:
            (words == null ? style : context.type.body).copyWith(color: color),
      );
    }

    final column =
        slots == null ? 0.0 : slots.head + slots.fraction + suffixSlot;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: math.min(column, maxWidth),
        maxWidth: maxWidth,
      ),
      // Right-aligned in both directions, so the points line up in RTL too.
      child: Align(
        alignment: Alignment.centerRight,
        widthFactor: 1,
        heightFactor: 1,
        child: content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _CopyTarget(
      text: value?.core,
      semanticLabel: '$label ${value?.words ?? value?.core ?? emptyDash}',
      builder: (copied) => Container(
        constraints: BoxConstraints(minHeight: Metrics.rowHeight(context)),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: c.outline, width: Metrics.hairline),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  context.digits(label),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.body.copyWith(color: c.textDim),
                ),
              ),
              const SizedBox(width: Gap.md),
              _underline(
                context,
                copied,
                _value(
                  context,
                  math.max(0.0, box.maxWidth - Gap.md - Metrics.labelMinWidth),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Caption label above the one display-size figure. A null [value] is the
/// empty state; the height is kept. Scales down to 20 px, then wraps.
class HeroFigure extends StatelessWidget {
  const HeroFigure({
    super.key,
    required this.label,
    required this.value,
    this.compact = false,
  });

  final String label;
  final ResultValue? value;

  /// Workspace under 640 px (touch devices are compact anyway).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final base = compact || Metrics.isTouch(context)
        ? type.displayCompact
        : type.display;
    final v = value;
    final words = v?.words;
    final p = v?.partsFor(DigitStyle.persianOf(context));
    final text = v == null
        ? emptyDash
        : words != null
            ? context.digits(words)
            : p?.display ?? context.digits(plainDisplay(v.core));
    final color = v == null || v.core == '-'
        ? c.textDim
        : v.tone == Tone.neu
            ? c.accent
            : c.tone(v.tone);
    final suffix = p?.suffix ?? '';

    return _CopyTarget(
      text: v?.core,
      semanticLabel: '$label $text',
      builder: (copied) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.digits(label), style: type.caption),
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  MediaQuery.textScalerOf(context).scale(base.fontSize!) *
                      base.height!,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final width = _width(context, text, base);
                final size = width <= box.maxWidth
                    ? base.fontSize!
                    : math.max(
                        Metrics.heroMinSize,
                        (base.fontSize! * box.maxWidth / width).floorToDouble(),
                      );
                return _underline(
                  context,
                  copied,
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: text.substring(0, text.length - suffix.length),
                        ),
                        TextSpan(
                          text: suffix,
                          style: TextStyle(color: c.textDim),
                        ),
                      ],
                    ),
                    textDirection: words == null ? TextDirection.ltr : null,
                    style: base.copyWith(color: color, fontSize: size),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// One tone-coloured line under the results; nothing when there is no verdict.
class VerdictLine extends StatelessWidget {
  const VerdictLine({super.key, required this.text, this.tone = Tone.neu});

  /// Localised from `verdictMsg`.
  factory VerdictLine.of(S s, CalcCells result, {Key? key}) {
    final verdict = result.ctx['verdict'];
    return VerdictLine(
      key: key,
      text: s.verdictText(result),
      tone: verdict is List && verdict.length > 1
          ? Tone.parse(verdict[1] as String)
          : Tone.neu,
    );
  }

  final String? text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final line = text;
    if (line == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.sm),
      child: Text(
        context.digits(line),
        style: context.type.body.copyWith(color: context.colors.tone(tone)),
      ),
    );
  }
}

/// Warn caption above the results; nothing when [text] is null.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.text});

  final String? text;

  @override
  Widget build(BuildContext context) {
    final line = text;
    if (line == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xs),
      child: Semantics(
        liveRegion: true,
        child: Text(
          line,
          style: context.type.caption.copyWith(color: context.colors.warn),
        ),
      ),
    );
  }
}
