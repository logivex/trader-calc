import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/metrics.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../../widgets/widgets.dart';

typedef PaletteItem = ({String label, String hint, VoidCallback run});

/// Python `Palette.filter`: every typed word occurs in the label.
List<PaletteItem> filterPalette(List<PaletteItem> items, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+'));
  return [
    for (final item in items)
      if (words.every(item.label.toLowerCase().contains)) item,
  ];
}

/// The command palette of docs/DESIGN.md section 6 (Python `Palette`): a text
/// field and a list; Up and Down move, Enter or a tap runs, Esc closes. It
/// pops with the action of the chosen row.
class CommandPalette extends StatefulWidget {
  const CommandPalette({super.key, required this.hint, required this.items});

  static const fieldKey = ValueKey<String>('palette-field');

  final String hint;
  final List<PaletteItem> items;

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  final ScrollController _scroll = ScrollController();
  late List<PaletteItem> _shown = widget.items;
  int _index = 0;
  bool _closed = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _filter(String query) {
    setState(() {
      _shown = filterPalette(widget.items, query);
      _index = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _move(int step) {
    if (_shown.isEmpty) return;
    setState(() => _index = (_index + step).clamp(0, _shown.length - 1));
    if (!_scroll.hasClients) return;
    final extent = Metrics.rowHeight(context);
    final view = _scroll.position;
    final top = _index * extent;
    if (top < view.pixels) {
      _scroll.jumpTo(top);
    } else if (top + extent > view.pixels + view.viewportDimension) {
      _scroll.jumpTo(top + extent - view.viewportDimension);
    }
  }

  void _close([VoidCallback? action]) {
    if (_closed) return;
    _closed = true;
    Navigator.of(context).pop(action);
  }

  void _runSelected() {
    if (_shown.isNotEmpty) _close(_shown[_index].run);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      _move(1);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _move(-1);
    } else if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter) {
      _runSelected();
    } else if (k == LogicalKeyboardKey.escape) {
      _close();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _row(BuildContext context, int i) {
    final item = _shown[i];
    final c = context.colors;
    final type = context.type;
    return NavTarget(
      semanticLabel: item.label,
      selected: i == _index,
      onTap: () => _close(item.run),
      minHeight: Metrics.rowHeight(context),
      builder: (context, selected) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(Gap.md, 0, Gap.md, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type.body.copyWith(color: selected ? c.accent : c.text),
              ),
            ),
            Text(
              item.hint,
              textDirection: TextDirection.ltr,
              style: type.caption,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final type = context.type;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            Gap.md, Metrics.paletteTop, Gap.md, Gap.md + keyboard),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: Metrics.paletteWidth,
              maxHeight: Metrics.paletteMaxHeight,
            ),
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: _onKey,
              child: TextFieldTapRegion(
                child: Material(
                  color: c.surfaceHigh,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: c.outline, width: Metrics.hairline),
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(Gap.md),
                        child: TextField(
                          key: CommandPalette.fieldKey,
                          autofocus: true,
                          style: type.body,
                          cursorColor: c.accent,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.go,
                          decoration: InputDecoration.collapsed(
                            hintText: widget.hint,
                            hintStyle: type.caption,
                          ),
                          onChanged: _filter,
                          onSubmitted: (_) => _runSelected(),
                        ),
                      ),
                      Flexible(
                        child: ListView.builder(
                          controller: _scroll,
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          itemExtent: Metrics.rowHeight(context),
                          itemCount: _shown.length,
                          itemBuilder: _row,
                        ),
                      ),
                    ],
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
