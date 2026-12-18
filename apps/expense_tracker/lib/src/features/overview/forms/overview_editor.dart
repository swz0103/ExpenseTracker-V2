import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../model/overview_settings.dart';
import '../model/overview_blocks.dart';

import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

// The settings the editor keeps the blocks in, for a page that opens it.
export '../model/overview_settings.dart' show OverviewSettings, OverviewTopic;

/// Lets the person put 總覽's blocks in another order and hide some;
/// each change is kept at once.
Future<void> editOverview(BuildContext context, OverviewSettings preferences) =>
    showSheet<void>(context, (_) => _OverviewEditor(preferences: preferences));

class _OverviewEditor extends StatefulWidget {
  const _OverviewEditor({required this.preferences});

  final OverviewSettings preferences;

  @override
  State<_OverviewEditor> createState() => _OverviewEditorState();
}

class _OverviewEditorState extends State<_OverviewEditor> {
  late var _choices = blocksFrom(widget.preferences.overview);

  void _keep(List<BlockChoice> choices) {
    setState(() {
      _choices = choices;
      _beforeReset = null;
    });
    widget.preferences.overviewSet(blocksToKeep(choices));
  }

  void _move(int from, int to) {
    Haptics.selection();
    final next = [..._choices];
    // [to] already counts the block taken out.
    next.insert(to, next.removeAt(from));
    _keep(next);
  }

  void _show(int index, bool shown) {
    final next = [..._choices];
    next[index] = (block: next[index].block, shown: shown);
    _keep(next);
  }

  /// The blocks as kept before 恢復預設, while its 復原 is offered: until
  /// another change. Null when there is nothing to take back.
  ({List<String>? blocks})? _beforeReset;

  /// Puts every block back, shown, in the app's order. Its 復原 (D82)
  /// takes the button's place, in the sheet rather than in a note the
  /// sheet would cover, and brings back the order kept before.
  void _reset() {
    final preferences = widget.preferences;
    final before = preferences.overview;
    preferences.overviewSet(null);
    setState(() {
      _choices = blocksFrom(null);
      _beforeReset = before == null ? null : (blocks: before);
    });
  }

  void _undoReset(List<String>? before) {
    widget.preferences.overviewSet(before);
    setState(() {
      _choices = blocksFrom(before);
      _beforeReset = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '調整總覽',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: TextSize.heading,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.s1),
          const Text(
            '拖曳右側把手排序，關掉的區塊不會顯示',
            textAlign: TextAlign.center,
            style: mutedSmall,
          ),
          const SizedBox(height: Space.s2),
          ReorderableListView(
            shrinkWrap: true,
            buildDefaultDragHandles: false,
            onReorderItem: _move,
            children: [
              for (final (i, (:block, :shown)) in _choices.indexed)
                Material(
                  key: ValueKey(block),
                  color: Colors.transparent,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    // The whole row shows or hides the block.
                    onTap: () => _show(i, !shown),
                    title: Text(
                      block.label,
                      style: TextStyle(
                        color: shown ? AppColors.ink : AppColors.muted,
                      ),
                    ),
                    leading: TickSwitch(
                      value: shown,
                      label: block.label,
                      onChanged: (on) => _show(i, on),
                    ),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.all(Space.s3),
                        child: Semantics(
                          label: '拖曳排序',
                          child: const GlyphIcon(
                            Glyph.sliders,
                            size: 20,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          switch (_beforeReset) {
            (:final blocks)? => TextButton(
              onPressed: () => _undoReset(blocks),
              child: const Text(Words.undo),
            ),
            null => TextButton(onPressed: _reset, child: const Text('恢復預設')),
          },
        ],
      ),
    );
  }
}
