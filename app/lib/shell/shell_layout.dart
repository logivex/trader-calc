/// Shell measurements of docs/DESIGN.md sections 3.3, 6 and 7.
abstract final class ShellLayout {
  /// From this window width: rail plus workspace (below: bottom navigation).
  static const double railBreakpoint = 840;

  /// From this window width the index column sits next to the workspace.
  static const double indexBreakpoint = 1100;

  static const double railWidth = 176;
  static const double indexWidth = 232;

  /// Rail item height.
  static const double railItemHeight = 32;

  /// Bottom navigation height.
  static const double bottomNavHeight = 48;

  /// The workspace never stretches past this width.
  static const double workspaceMaxWidth = 1120;

  /// The index page (under 1100 px) is a list, not a wide table.
  static const double indexPageMaxWidth = 480;
}
