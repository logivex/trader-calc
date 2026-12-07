import 'messages.dart';

/// Semantic colour of a result cell. The UI maps each tone to a design token.
enum Tone {
  /// Profit / good.
  pos,

  /// Loss / bad.
  neg,

  /// Caution.
  warn,

  /// Highlight / key figure.
  acc,

  /// Plain.
  neu;

  /// Parses the short names used in the golden files (`"pos"`, `"neg"`, ...).
  static Tone parse(String s) => Tone.values.firstWhere(
        (t) => t.name == s,
        orElse: () => throw FormatException('Unknown tone: $s'),
      );
}

/// One formatted result cell. [text] is the **English reference string**;
/// it must match the golden files exactly. Localisation happens in the UI layer.
class Cell {
  const Cell(this.text, this.tone, {this.msg});

  /// A word-bearing cell built from [msg] (`Safe`, `Never`, `~ {0} trades`...):
  /// [text] is `msg.en`.
  factory Cell.fromMsg(Msg msg, Tone tone) => Cell(msg.en, tone, msg: msg);

  final String text;
  final Tone tone;

  /// Structured twin of [text] for the UI to localise; null for plain numbers.
  /// Not part of `==`/`hashCode` (text + tone only), so golden comparisons
  /// are unaffected.
  final Msg? msg;

  @override
  String toString() => 'Cell($text, ${tone.name})';

  @override
  bool operator ==(Object other) =>
      other is Cell && other.text == text && other.tone == tone;

  @override
  int get hashCode => Object.hash(text, tone);
}

/// What a calculator returns. Mirrors the three shapes in `calculators.json`:
/// a list of cells (+ ctx), a validation message string, or a raised error.
sealed class CalcOutcome {
  const CalcOutcome();
}

/// Successful run. [ctx] carries the extras the UI needs (verdict, chart data...).
/// Values are plain JSON-like data: num, String, List, Map.
///
/// [verdictMsg] and [labelMsgs] are the structured twins of `ctx['verdict']`
/// and `ctx['labels']`. They live outside [ctx] on purpose: [ctx] must stay
/// equal to the golden JSON.
final class CalcCells extends CalcOutcome {
  const CalcCells(
    this.cells, [
    this.ctx = const {},
    this.verdictMsg,
    this.labelMsgs = const [],
  ]);

  final List<Cell> cells;
  final Map<String, Object?> ctx;

  /// Message behind `ctx['verdict'][0]`; null when there is no verdict.
  final Msg? verdictMsg;

  /// Messages behind the non-null entries of `ctx['labels']`, index for index
  /// (null where the label is null). Empty when the calculator has no labels.
  final List<Msg?> labelMsgs;
}

/// Input validation message shown to the user (English reference text).
final class CalcMessage extends CalcOutcome {
  const CalcMessage(this.message, {this.msg});

  /// A validation message built from [msg]: [message] is `msg.en`.
  factory CalcMessage.fromMsg(Msg msg) => CalcMessage(msg.en, msg: msg);

  final String message;

  /// Structured twin of [message] for the UI to localise.
  final Msg? msg;
}

/// The reference core raised (ZeroDivisionError, ValueError, OverflowError).
/// The UI shows a generic "can't calculate" message.
final class CalcRaised extends CalcOutcome {
  const CalcRaised(this.kind);

  final String kind;
}
