import 'package:core/money/typed_text.dart' show searchKey;
import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/search_box.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../messages/icon_messages.dart';
import 'icons.dart';
import 'narrow_row.dart';

/// Groups of marks to choose from: each group's name, and its marks as
/// the key the ledger keeps and the name under it.
typedef IconGroups = List<(String, List<(String, String)>)>;

/// 選圖示: the marks of [groups] in a sheet, each with its name; a pill to
/// each group on a row that slides, and a magnifier that looks through
/// all of them by name. Gives the key picked, or null when closed.
Future<String?> pickIcon(
  BuildContext context, {
  required IconGroups groups,
  required String? selected,
  required Color color,
}) => showSheet<String>(
  context,
  height: 0.75,
  (_) => _IconPicker(groups: groups, selected: selected, color: color),
);

class _IconPicker extends StatefulWidget {
  const _IconPicker({
    required this.groups,
    required this.selected,
    required this.color,
  });

  final IconGroups groups;
  final String? selected;
  final Color color;

  @override
  State<_IconPicker> createState() => _IconPickerState();
}

class _IconPickerState extends State<_IconPicker> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// The pill chosen: 0 is every group, 1 the first of them.
  var _group = 0;
  var _searching = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _show(VoidCallback change) {
    setState(change);
    // From the top of what is shown now.
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _openSearch() {
    _show(() => _searching = true);
    _focus.requestFocus();
  }

  void _closeSearch() => _show(() {
    _searching = false;
    _text.clear();
  });

  /// What the pill or the words typed leave of the groups. A group whose
  /// own name is typed is shown whole.
  IconGroups get _shown {
    final key = _searching ? searchKey(_text.text) : '';
    if (key.isEmpty) {
      return _group == 0 || _searching
          ? widget.groups
          : [widget.groups[_group - 1]];
    }
    return [
      for (final (group, marks) in widget.groups)
        if (searchKey(group).contains(key))
          (group, marks)
        else if ([
              for (final mark in marks)
                if (searchKey(mark.$2).contains(key)) mark,
            ]
            case final found when found.isNotEmpty)
          (group, found),
    ];
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        IconWords.title,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: TextSize.heading,
          fontWeight: FontWeight.w800,
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.s5,
          Space.s2,
          Space.s5,
          Space.s1,
        ),
        child: _tools(),
      ),
      Expanded(child: LayoutBuilder(builder: _marks)),
    ],
  );

  Widget _tools() => Row(
    children: [
      Expanded(
        child: _searching
            ? TextField(
                controller: _text,
                focusNode: _focus,
                textInputAction: TextInputAction.search,
                decoration: searchBoxLook(
                  context,
                  hint: IconWords.hint,
                  onClear: _closeSearch,
                  onSheet: true,
                ),
                onChanged: (_) => _show(() {}),
              )
            : SlidingPills(
                labels: [
                  IconWords.all,
                  for (final (group, _) in widget.groups) group,
                ],
                selected: _group,
                onSelected: (i) => _show(() => _group = i),
              ),
      ),
      if (!_searching) ...[
        const SizedBox(width: Space.s1),
        NarrowButton(
          glyph: Glyph.search,
          label: IconWords.search,
          onTap: _openSearch,
        ),
      ],
    ],
  );

  /// The marks shown, a row built as it comes into sight: there are
  /// hundreds of them.
  Widget _marks(BuildContext context, BoxConstraints box) {
    final shown = _shown;
    if (shown.isEmpty) {
      return EmptyState(
        glyph: Glyph.search,
        color: AppColors.faint,
        message: IconWords.notFound(_text.text.trim()),
      );
    }
    final growth = textGrowth(context).clamp(1.0, 1.7);
    final across = ((box.maxWidth - Space.s5 * 2) / (_slot * growth))
        .floor()
        .clamp(2, 12);
    // A line to a group's name, then a line to each row of its marks.
    final lines = <Widget Function()>[
      for (final (group, marks) in shown) ...[
        if (shown.length > 1) () => _heading(group),
        for (var i = 0; i < marks.length; i += across)
          () => _row(marks.skip(i).take(across).toList(), across),
      ],
    ];
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
      itemCount: lines.length,
      itemBuilder: (context, i) => lines[i](),
    );
  }

  /// The least room a mark takes across, at the usual text size.
  static const _slot = 60.0;

  Widget _heading(String group) => Padding(
    padding: const EdgeInsets.only(top: Space.s3, bottom: Space.s1),
    child: Semantics(header: true, child: Text(group, style: mutedSmall)),
  );

  Widget _row(List<(String, String)> marks, int across) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < across; i++)
        Expanded(child: i < marks.length ? _mark(marks[i]) : const SizedBox()),
    ],
  );

  Widget _mark((String, String) mark) {
    final (key, name) = mark;
    final chosen = key == widget.selected;
    return TapArea(
      label: IconWords.mark(name),
      selected: chosen,
      onTap: () => Navigator.of(context).pop(key),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s1 + Space.half),
        child: Column(
          children: [
            IconChoiceSquare(
              icon: iconFor(key),
              color: widget.color,
              selected: chosen,
            ),
            const SizedBox(height: Space.half),
            Text(
              name,
              textAlign: TextAlign.center,
              style: chosen
                  ? mutedTiny.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    )
                  : mutedTiny,
            ),
          ],
        ),
      ),
    );
  }
}
