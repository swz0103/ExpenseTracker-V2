import 'package:core/money/typed_text.dart' show searchKey;
import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../../../core/messages/validation_messages.dart' show tooManyTagsWords;

// Picking a merchant or tags: typed, or chosen from those used before.

/// A merchant's name, typed or picked from those used before.
class MerchantPicker extends StatefulWidget {
  const MerchantPicker({
    super.key,
    required this.known,
    required this.initial,
    required this.onDone,
  });

  final List<String> known;
  final String initial;
  final ValueChanged<String> onDone;

  @override
  State<MerchantPicker> createState() => _MerchantPickerState();
}

class _MerchantPickerState extends State<MerchantPicker> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typed = _text.text.trim();
    // Matched as 紀錄's search matches (review 67 #4).
    final key = searchKey(typed);
    final matches = [
      for (final name in widget.known)
        if (key.isEmpty || searchKey(name).contains(key)) name,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _text,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: (value) => widget.onDone(value.trim()),
          decoration: InputDecoration(
            hintText: '商家名稱',
            hintMaxLines: hintLines(context),
            filled: true,
            fillColor: AppColors.tile,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.large),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: Space.s2),
        Column(
          children: [
            if (typed.isNotEmpty && !widget.known.contains(typed))
              ListTile(
                leading: const GlyphIcon(Glyph.add, color: AppColors.accent),
                title: Text('新增「$typed」'),
                onTap: () => widget.onDone(typed),
              ),
            for (final name in matches.take(12))
              ListTile(
                leading: const GlyphIcon(Glyph.store, color: AppColors.accent),
                title: Text(name),
                onTap: () => widget.onDone(name),
              ),
            if (widget.initial.isNotEmpty)
              ListTile(
                leading: const GlyphIcon(Glyph.close, color: AppColors.muted),
                title: const Text('不記商家'),
                onTap: () => widget.onDone(''),
              ),
          ],
        ),
      ],
    );
  }
}

/// The most tags an entry holds.
const maxEntryTags = 16;

/// Tags to put on an entry: those in use, and new ones; past
/// [maxEntryTags], it says so.
class TagPicker extends StatefulWidget {
  const TagPicker({
    super.key,
    required this.known,
    required this.initial,
    required this.onDone,
  });

  final List<String> known;
  final List<String> initial;
  final ValueChanged<List<String>> onDone;

  @override
  State<TagPicker> createState() => _TagPickerState();
}

class _TagPickerState extends State<TagPicker> {
  late final _picked = [...widget.initial];
  final _text = TextEditingController();

  /// A tag was turned away for there being [maxEntryTags] already.
  var _full = false;

  /// Puts [tag] on, when there is room; says so when there is none.
  void _pick(String tag) {
    if (_picked.contains(tag)) return;
    if (_picked.length < maxEntryTags) {
      _picked.add(tag);
    } else {
      _full = true;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _add() {
    final tag = _text.text.trim().replaceAll('#', '');
    if (tag.isEmpty) return;
    setState(() {
      _pick(tag);
      _text.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = {...widget.known, ..._picked}.toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in all)
              FilterChip(
                label: Text('#$tag'),
                selected: _picked.contains(tag),
                onSelected: (on) => setState(() {
                  if (on) {
                    _pick(tag);
                  } else {
                    _picked.remove(tag);
                    _full = false;
                  }
                }),
              ),
          ],
        ),
        if (_full)
          Padding(
            padding: const EdgeInsets.only(top: Space.s2),
            child: Text(tooManyTagsWords(maxEntryTags), style: dangerText),
          ),
        const SizedBox(height: Space.s3),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                onSubmitted: (_) => _add(),
                decoration: InputDecoration(
                  hintText: '新標籤',
                  hintMaxLines: hintLines(context),
                  filled: true,
                  fillColor: AppColors.tile,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(Radii.large),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: Words.add,
              onPressed: _add,
              icon: const GlyphIcon(Glyph.add, color: AppColors.accent),
            ),
          ],
        ),
        const SizedBox(height: Space.s3),
        FilledButton(
          onPressed: () => widget.onDone(_picked),
          style: solidButton(
            AppColors.accent,
            minimumSize: Size.fromHeight(Controls.button),
          ),
          child: const Text(Words.done),
        ),
      ],
    );
  }
}
