import 'package:flutter/widgets.dart';

import '../l10n/persian_digits.dart';

/// Whether results are drawn with Persian digits (Settings > Persian digits).
/// Placed once above the navigator; widgets that draw a result read it with
/// [DigitStyleContext]. Without it (a test that pumps one widget) digits stay
/// Western.
class DigitStyle extends InheritedWidget {
  const DigitStyle({super.key, required this.persian, required super.child});

  final bool persian;

  static bool persianOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DigitStyle>()?.persian ??
      false;

  @override
  bool updateShouldNotify(DigitStyle old) => persian != old.persian;
}

extension DigitStyleContext on BuildContext {
  /// [text] as it is drawn: a sentence or word cell with Persian digits when
  /// the setting is on, unchanged otherwise. Never use it for what is copied,
  /// typed or stored.
  String digits(String text) =>
      DigitStyle.persianOf(this) ? persianText(text) : text;
}
