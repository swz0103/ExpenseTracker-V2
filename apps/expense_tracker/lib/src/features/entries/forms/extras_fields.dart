import 'package:flutter/material.dart';

import 'package:design/keys.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../../../core/widgets/amount_pad.dart' show SaveTick;

import '../model/compose_form.dart';
import 'compose_actions.dart';
import 'compose_chips.dart';
import 'fields_fold.dart';
import 'note_field.dart';
import 'receipt_images.dart';

import 'package:design/words/words.dart';

/// The merchant, tags, note and receipt behind one pill at the foot of the
/// entry form, which shows what is filled in; open, they take the keypad's
/// place ([panel]). Looked at, they are no list: the note a large box with
/// the receipt beside it, merchants and tags words in a row.
final class ExtrasFields {
  const ExtrasFields(this._a);

  final ComposeActions _a;

  ComposeForm get _f => _a.form;

  /// The fold, the merchant only for a spending ([expense]).
  Widget build({required bool expense}) {
    final filled = [
      if (expense && _f.merchant.isNotEmpty) _f.merchant,
      for (final tag in _f.tags) '#$tag',
      if (_a.note.text.trim().isNotEmpty) _a.note.text.trim(),
      if (_f.receipt != null) Words.receipt,
    ];
    final photos = _a.photos;
    final withPhoto = photos != null || _f.receipt != null;
    if (_a.viewing && filled.isEmpty) return const SizedBox.shrink();
    final names = [
      if (expense) Words.merchant,
      Words.tag,
      Words.note,
      if (withPhoto) Words.receipt,
    ];
    return FieldsFold(
      headingKey: Keys.extras,
      viewing: _a.viewing,
      onToggle: () => _a.update(() => _f.more = !_f.more),
      closed: filled.isEmpty ? names.join('、') : filled.join(' · '),
      open: _f.more || _a.viewing,
      body: [
        // With the keypad under the form they open in its place (panel).
        if (_a.viewing) ..._body(expense: expense, photos: photos),
      ],
    );
  }

  /// What is filled in, as it is looked at.
  List<Widget> _body({
    required bool expense,
    required ReceiptImages? photos,
  }) => [
    // The square as tall as the note box and level with it.
    IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: NoteField(controller: _a.note, viewing: true, lines: 3),
          ),
          if (photos != null && _f.receipt != null) ...[
            const SizedBox(width: Space.s2),
            Padding(
              padding: const EdgeInsets.only(top: Space.s2),
              child: _a.receiptSquare(photos),
            ),
          ],
        ],
      ),
    ),
    if (expense && _f.merchant.isNotEmpty) ...[
      const GroupLabel(Words.merchant),
      WordRow([
        for (final name in _f.merchantChoices())
          WordChip(name, () {}, color: _a.color, picked: name == _f.merchant),
      ]),
    ],
    if (_f.tags.isNotEmpty) ...[
      const GroupLabel(Words.tag),
      WordRow([
        for (final tag in _f.tagChoices())
          WordChip(
            '#$tag',
            () {},
            color: _a.color,
            picked: _f.tags.contains(tag),
          ),
      ]),
    ],
  ];

  /// 商家、標籤、備註 opened in the keypad's place (2026-12-20): the
  /// merchants and tags each a row with its name before it, then the
  /// note on one line, the receipt and ✓, read as [done], doing [onDone].
  Widget panel({
    required bool expense,
    required String done,
    required VoidCallback onDone,
  }) {
    final photos = _a.photos;
    return ColoredBox(
      color: PressColors.pad,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.s4,
          Space.s2,
          Space.s4,
          Space.s4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (expense)
              _named(Words.merchant, [
                for (final name in _f.merchantChoices())
                  WordChip(
                    name,
                    () => _a.update(() => _f.toggleMerchant(name)),
                    color: _a.color,
                    fill: _key,
                    picked: name == _f.merchant,
                  ),
                WordChip('＋', _a.pickMerchant, color: _a.color, fill: _key),
              ]),
            _named(Words.tag, [
              for (final tag in _f.tagChoices())
                WordChip(
                  '#$tag',
                  () => _a.update(() => _f.toggleTag(tag)),
                  color: _a.color,
                  fill: _key,
                  picked: _f.tags.contains(tag),
                ),
              WordChip('＋', _a.pickTags, color: _a.color, fill: _key),
            ]),
            const SizedBox(height: Space.s2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: NoteField(
                    controller: _a.note,
                    viewing: false,
                    fill: _key,
                    hintInk: PressColors.quiet,
                  ),
                ),
                if (photos != null) ...[
                  const SizedBox(width: Space.s2),
                  _a.receiptSquare(photos),
                ],
                const SizedBox(width: Space.s2),
                SaveTick(color: _a.color, label: done, onTap: onDone),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// A row of words to pick with its [name] before it.
  Widget _named(String name, List<Widget> words) => Padding(
    padding: const EdgeInsets.only(top: Space.s2),
    child: Row(
      children: [
        Text(name, style: mutedSmall),
        const SizedBox(width: Space.s3),
        Expanded(child: WordRow(words)),
      ],
    ),
  );

  /// The fill of what is picked or typed in the panel: the keypad's
  /// keys', which shows on the panel's grey.
  static const _key = PressColors.padKey;
}
