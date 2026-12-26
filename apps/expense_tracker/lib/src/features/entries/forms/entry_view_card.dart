import 'dart:async';

import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/dialogs.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/display/shown.dart';

import '../../../core/widgets/icons.dart';
import '../../../core/widgets/shown_amounts.dart';
import '../../../core/widgets/entry_tile.dart' show entrySpoken;
import '../model/compose_form.dart';
import '../model/entry_details.dart';
import 'receipt_images.dart';
import 'compose_cards.dart';
import 'compose_mode_look.dart';

import 'package:design/words/words.dart';
import 'package:ledger_captures/ledger_captures.dart' show sourceLabel;

/// The card on top of an entry looked at, in its colour: its mark, what
/// it is (its category, then the kind of entry, [mode]), what it is
/// called ([title]) and its amount at the top; then [chips], each a
/// detail written with it, small on white.
class EntryViewCard extends StatelessWidget {
  const EntryViewCard({
    super.key,
    required this.ledger,
    required this.entry,
    required this.title,
    required this.mode,
    this.chips = const [],
  });

  final Ledger ledger;
  final Entry entry;
  final String title;
  final ComposeMode mode;

  /// Each as (what it is, what was written); only what is written shows.
  final List<(String, String)> chips;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final category = ledger.category(e.category);
    final trade = e.type.index >= EntryType.buy.index;
    final (Glyph glyph, Color color) = switch (e.type) {
      EntryType.transfer => (Glyph.transfer, AppColors.transfer),
      _ when trade => (Glyph.investment, AppColors.investment),
      _ => (iconFor(category.icon), shownColor(Color(category.color))),
    };
    final kind = switch (e.type) {
      EntryType.transfer => mode.label,
      _ when trade => mode.label,
      _ => '${category.name} · ${mode.label}',
    };
    final (figure, amountStyle, amount) = _amount();
    return ColorCard(
      color: color,
      radius: Radii.largeIncreased,
      child: LayoutBuilder(
        builder: (context, box) {
          // The amount goes beside the title when both fit on one line,
          // and under it otherwise: a short title is never broken for it.
          final beside =
              IconTile.medium +
              Space.s3 +
              Space.s2 +
              _wide(context, title, _OpenedTitle.style) +
              _wide(context, figure, amountStyle);
          final below = largeText(context) || beside > box.maxWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SquareIcon(glyph, color, size: IconTile.medium),
                  const SizedBox(width: Space.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        OneLine(kind, style: _kindStyle(color)),
                        _OpenedTitle(title),
                      ],
                    ),
                  ),
                  if (!below) ...[const SizedBox(width: Space.s2), amount],
                ],
              ),
              if (below) ...[
                const SizedBox(height: Space.s2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: amount,
                ),
              ],
              if (chips.isNotEmpty) ...[
                const SizedBox(height: Space.s3),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (label, value) in chips)
                      _Chip(label: label, value: value),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// The amount as written, how, and the words that show it.
  (String, TextStyle, Widget) _amount() {
    final e = entry;
    final currency = ledger.account(e.account).currency;
    final figure = '${entrySign(e.type)}${ledger.moneyIn(e.amount, currency)}';
    final amountStyle = TextStyle(
      fontSize: TextSize.figure,
      fontWeight: FontWeight.w800,
      height: 1.15,
      color: e.type == EntryType.transfer ? AppColors.ink : mode.color,
    );
    final amount = Text(
      figure,
      // The card shows a trade's traded value, so reads that.
      semanticsLabel: entrySpoken(
        e,
        currency: currency,
        hidden: ledger.amounts.hidden,
        gross: true,
      ),
      maxLines: 1,
      style: amountStyle,
    );
    return (figure, amountStyle, amount);
  }
}

/// What kind an entry is, on its card in [color]'s deep tint.
TextStyle _kindStyle(Color color) => TextStyle(
  fontSize: TextSize.small,
  fontWeight: FontWeight.w700,
  color: deepOf(color),
);

/// How wide [words] are on one line in [style], at the size words are
/// shown in [context].
double _wide(BuildContext context, String words, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: words,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textScaler: TextScaler.linear(textGrowth(context)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// A detail on an entry's card, small on white: what was written, read
/// with what it is ([label]).
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.s3,
      vertical: Space.s1,
    ),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(Radii.medium),
    ),
    child: Text(
      value,
      semanticsLabel: '$label $value',
      style: const TextStyle(
        fontSize: TextSize.small,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// An entry's title on its card: two lines, cut short past them; a tap
/// shows it whole and another cuts it again. A long note is often the
/// title, and is read here rather than in 編輯, where it could be
/// changed by mistake.
class _OpenedTitle extends StatefulWidget {
  const _OpenedTitle(this.title);

  final String title;

  /// How the title is written.
  static const style = TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w800,
  );

  @override
  State<_OpenedTitle> createState() => _OpenedTitleState();
}

class _OpenedTitleState extends State<_OpenedTitle> {
  var _whole = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() => _whole = !_whole),
    // A screen reader reads it whole either way.
    child: WholeText(
      widget.title,
      lines: _whole ? _allLines : 2,
      style: _OpenedTitle.style,
    ),
  );

  /// More lines than any title takes: the longest note the book keeps
  /// fits.
  static const _allLines = 1 << 16;
}

/// An entry looked at, [entry] as it stands: its marks ([marks], and 定期
/// for one booked by a recurring item), its [EntryViewCard] with the
/// account, day, merchant and tags on it, its note and receipt photo in
/// one cell, then a tile for each other thing written with it, two to a
/// row. Nothing that was left empty shows.
class EntryView extends StatelessWidget {
  const EntryView({
    super.key,
    required this.ledger,
    required this.entry,
    required this.mode,
    required this.marks,
    required this.photos,
    required this.receipt,
  });

  final Ledger ledger;
  final Entry entry;
  final ComposeMode mode;
  final List<(String, Color)> marks;
  final ReceiptImages? photos;
  final String? receipt;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final title = entryTitle(ledger.accounts, e);
    final photos = this.photos;
    final receipt = this.receipt;
    final parts = entryParts(
      entryDetails(
        ledger.accounts,
        e,
        title,
        today: ledger.today,
        shown: Shown(ledger.amounts.hidden),
        heardFrom: {
          for (final s
              in ledger.captures.ofEntry(e.id)?.sources ?? <CaptureSource>[])
            sourceLabel(s.from),
        },
      ),
    );
    final photo = photos != null && receipt != null
        ? photos.image(receipt)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (marks.isNotEmpty || e.recurring != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s2),
            child: Wrap(
              spacing: 6,
              children: [
                if (e.recurring != null) const Pill('定期'),
                for (final (label, c) in marks) Pill(label, color: c),
              ],
            ),
          ),
        EntryViewCard(
          ledger: ledger,
          entry: e,
          title: title,
          mode: mode,
          chips: parts.chips,
        ),
        if (parts.note != null || photo != null) ...[
          const SizedBox(height: Space.s2),
          _NoteCell(note: parts.note, photo: photo),
        ],
        if (parts.cells.isNotEmpty) ...[
          const SizedBox(height: Space.s2),
          CardGrid(gap: 8, [
            for (final (label, value) in parts.cells)
              ViewFieldTile(label: label, value: value),
          ]),
        ],
      ],
    );
  }
}

/// An entry's [note] and its receipt [photo] in one cell: the note on the
/// left, the photo small on the right, opened whole with a tap.
class _NoteCell extends StatelessWidget {
  const _NoteCell({required this.note, required this.photo});

  final String? note;
  final ImageProvider? photo;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    final photo = this.photo;
    return Container(
      padding: const EdgeInsets.all(Space.s3),
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OneLine(
                  note != null ? Words.note : Words.receipt,
                  style: mutedCaption,
                ),
                if (note != null)
                  WholeText(
                    note,
                    style: const TextStyle(
                      fontSize: TextSize.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
          if (photo != null) ...[
            const SizedBox(width: Space.s3),
            TapArea(
              label: '查看收據',
              onTap: () =>
                  unawaited(showImage(context, photo, label: Words.receipt)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.medium),
                child: Image(
                  image: photo,
                  width: Controls.tall,
                  height: Controls.tall,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: Controls.tall,
                    height: Controls.tall,
                    color: AppColors.white,
                    alignment: Alignment.center,
                    child: const GlyphIcon(
                      Glyph.camera,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
