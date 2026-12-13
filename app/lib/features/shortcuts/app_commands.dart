import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The shortcut table of docs/DESIGN.md section 9 (Python `bind_all`). "Mod"
/// is Cmd on macOS and Ctrl elsewhere.
enum CommandKind {
  palette,
  calculator,
  next,
  previous,
  clear,
  copy,
  settings,
}

/// A command; the number is the index order position for
/// [CommandKind.calculator] and 0 otherwise.
typedef AppCommand = (CommandKind, int);

/// Mod+1 ... Mod+9, Mod+0.
final List<LogicalKeyboardKey> _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
  LogicalKeyboardKey.digit0,
];

/// The command of a key press, or null. Alt is never part of a shortcut:
/// AltGr arrives as Ctrl+Alt on Windows and types characters.
AppCommand? commandForKey(
  LogicalKeyboardKey key, {
  required bool control,
  required bool meta,
  required bool shift,
  required bool alt,
  required bool mac,
}) {
  if (alt) return null;
  // Ctrl+Tab and Ctrl+PageDown are Ctrl on every platform.
  if (control && !meta) {
    if (key == LogicalKeyboardKey.tab) {
      return (shift ? CommandKind.previous : CommandKind.next, 0);
    }
    if (!shift && key == LogicalKeyboardKey.pageDown) {
      return (CommandKind.next, 0);
    }
    if (!shift && key == LogicalKeyboardKey.pageUp) {
      return (CommandKind.previous, 0);
    }
  }
  if (!(mac ? meta && !control : control && !meta)) return null;
  if (shift) {
    return key == LogicalKeyboardKey.keyC ? (CommandKind.copy, 0) : null;
  }
  if (key == LogicalKeyboardKey.keyP || key == LogicalKeyboardKey.keyK) {
    return (CommandKind.palette, 0);
  }
  if (key == LogicalKeyboardKey.keyL) return (CommandKind.clear, 0);
  if (key == LogicalKeyboardKey.comma) return (CommandKind.settings, 0);
  if (key == LogicalKeyboardKey.bracketRight) return (CommandKind.next, 0);
  if (key == LogicalKeyboardKey.bracketLeft) return (CommandKind.previous, 0);
  final digit = _digits.indexOf(key);
  return digit < 0 ? null : (CommandKind.calculator, digit);
}

/// The keys of [command] as shown to the user, the main one first. Key names
/// stay Latin in both languages.
List<String> shortcutKeys(AppCommand command, {required bool mac}) {
  final mod = mac ? '⌘' : 'Ctrl+';
  final ctrl = mac ? '⌃' : 'Ctrl+';
  final shift = mac ? '⇧' : 'Shift+';
  return switch (command.$1) {
    CommandKind.palette => ['${mod}P', '${mod}K'],
    CommandKind.calculator => ['$mod${(command.$2 + 1) % 10}'],
    CommandKind.next => ['${ctrl}Tab', '$mod]', '${ctrl}PageDown'],
    CommandKind.previous => [
        '$ctrl${shift}Tab',
        '$mod[',
        '${ctrl}PageUp',
      ],
    CommandKind.clear => ['${mod}L'],
    CommandKind.copy => [mac ? '⇧⌘C' : 'Ctrl+Shift+C'],
    CommandKind.settings => ['$mod,'],
  };
}

/// Keys that belong to fields, the palette and the scientific calculator;
/// they are listed in Settings and handled where they act.
const enterKeyNames = ['Enter'];
const escKeyNames = ['Esc'];
const historyKeyNames = ['↑', '↓'];
List<String> tabKeyNames({required bool mac}) =>
    ['Tab', mac ? '⇧Tab' : 'Shift+Tab'];

/// A screen that Clear and Copy results act on (Python `clear_current`,
/// `copy_current`).
abstract interface class CommandTarget {
  void clearCommand();
  void copyCommand();
}

/// The screens on display; the newest one is current (during a screen fade the
/// old one is still attached).
class CommandTargets {
  final List<CommandTarget> _targets = [];

  CommandTarget? get current => _targets.isEmpty ? null : _targets.last;

  void attach(CommandTarget target) => _targets.add(target);

  void detach(CommandTarget target) => _targets.remove(target);
}

final commandTargetsProvider =
    Provider<CommandTargets>((ref) => CommandTargets());
