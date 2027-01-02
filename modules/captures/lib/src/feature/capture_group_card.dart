import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/capture_draft.dart';
import '../calc/capture_groups.dart';
import '../model/words.dart';
import 'capture_row.dart';
import 'capture_tick.dart';
import 'captures_looks.dart';

/// What waits on one card, in that card's own colour: a row for each, with
/// a tick for those that can be booked as they stand. On a card the book
/// does not know, [onPickCard] asks which it is; the e-invoices have one
/// button for what pays them, [onPickPayer]; what could not be read is
/// shown as it was written, and [onSkip] leaves all of it out. Of a long
/// one only the first [few] are shown until [onAll].
class CaptureGroupCard extends StatelessWidget {
  const CaptureGroupCard({
    super.key,
    required this.scope,
    required this.group,
    required this.ticked,
    required this.onTick,
    required this.onOpen,
    required this.onPickCard,
    required this.onPickPayer,
    required this.onSkip,
    this.onAll,
  });

  /// How many rows a group of more than [most] begins with.
  static const few = 5;
  static const most = 8;

  final CapturesScope scope;
  final CaptureGroup group;

  /// The ids of the captures ticked.
  final Set<String> ticked;
  final ValueChanged<CaptureDraft> onTick;
  final ValueChanged<CaptureDraft> onOpen;
  final VoidCallback onPickCard;
  final VoidCallback onPickPayer;
  final VoidCallback onSkip;

  /// Shows the rest of a long group; null once all of it is.
  final VoidCallback? onAll;

  bool get _short => onAll != null && group.drafts.length > most;

  (Glyph, Color) get _look => switch (group.card) {
    _ when group.invoices => (Glyph.ticket, AppColors.goldText),
    final card? => scope.looks.cardLook(scope.page.book, card.id),
    null => (group.unread ? Glyph.info : Glyph.card, AppColors.muted),
  };

  String get _name {
    if (group.unread) return CaptureWords.unread;
    if (group.invoices) return CaptureWords.invoices;
    if (group.card case final card?) return card.name;
    return switch (group.digits) {
      final digits? => CaptureWords.lastFour(digits),
      null => CaptureWords.noCard,
    };
  }

  /// What the group's own button does; none on a card the book knows. A
  /// message that named no card has no digits to know one by.
  Widget? get _button {
    if (group.invoices) {
      final name = group.card?.name;
      return _HeadButton(
        name ?? CaptureWords.pickPayer,
        onPickPayer,
        spoken: name == null ? null : CaptureWords.spokenPayer(name),
      );
    }
    if (group.card != null) return null;
    return group.unread || group.digits == null
        ? _HeadButton(CaptureWords.skipAll, onSkip)
        : _HeadButton(CaptureWords.pickCard, onPickCard);
  }

  Widget _row(BuildContext context, CaptureDraft draft) {
    final capture = draft.capture;
    final id = capture.id;
    final shop = shopOf(capture, known: draft.entry.merchant);
    final when = whenOf(capture, scope.page.book.today);
    // What is to be looked at before it is booked.
    final doubt = [
      if (capture.unverified) CaptureWords.notVerified,
      if (draft.like) CaptureWords.like,
    ];
    final said = doubt.isEmpty ? [draft.entry.category] : doubt;
    if (capture.text case final text?) {
      return CaptureRow(
        key: ValueKey('capture:$id'),
        mark: _look,
        title: shop,
        line: TextSpan(
          text: CaptureWords.line([...doubt, scope.message(text)]),
        ),
        message: true,
        spoken: CaptureWords.spokenLine([
          shop,
          when,
          ...doubt,
          scope.spokenMessage(text),
        ]),
        onTap: () => onOpen(draft),
      );
    }
    final marked = TextSpan(
      text: CaptureWords.line(doubt),
      style: const TextStyle(
        color: AppColors.goldText,
        fontWeight: FontWeight.w700,
      ),
    );
    final apart = doubt.isNotEmpty && largeText(context);
    return CaptureRow(
      key: ValueKey('capture:$id'),
      mark: scope.looks.categoryLook(scope.page.book, draft.entry.category),
      title: shop,
      line: doubt.isNotEmpty && !apart
          ? TextSpan(text: CaptureWords.line([when, '']), children: [marked])
          : TextSpan(text: apart ? when : CaptureWords.line([when, ...said])),
      second: apart ? marked : null,
      spoken: CaptureWords.spokenLine([
        shop,
        scope.spoken(capture.amount),
        when,
        ...said,
      ]),
      // Exception to amounts with their currency: read in NT$ only.
      amount: scope.spent(capture.amount),
      onTap: () => onOpen(draft),
      end: draft.ready
          ? CaptureTick(
              key: ValueKey('capture-tick:$id'),
              on: ticked.contains(id),
              shop: shop,
              onTap: () => onTick(draft),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final (glyph, color) = _look;
    return ColorCard(
      color: color,
      amount: 0.14,
      radius: Radii.largeIncreased,
      // A tick is pressed in more room than it is drawn in: the card's
      // side gives it back.
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s1,
        Space.s1,
        Space.s1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Space.s10),
            child: Row(
              children: [
                GlyphIcon(glyph, size: 18, color: deepOf(color)),
                const SizedBox(width: Space.s2),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: OneLine(
                      _name,
                      style: TextStyle(
                        fontSize: TextSize.body,
                        fontWeight: FontWeight.w800,
                        color: deepOf(color),
                      ),
                    ),
                  ),
                ),
                ?_button,
              ],
            ),
          ),
          for (final (i, draft)
              in group.drafts
                  .take(_short ? few : group.drafts.length)
                  .indexed) ...[
            if (i > 0)
              Container(
                height: 1,
                margin: const EdgeInsets.only(
                  left: IconTile.medium + Space.s3,
                  right: Space.s3,
                ),
                color: color.withValues(alpha: 0.14),
              ),
            Padding(
              padding: EdgeInsets.only(right: draft.ready ? 0 : Space.s3),
              child: _row(context, draft),
            ),
          ],
          if (_short)
            Align(
              child: TextButton(
                onPressed: onAll,
                child: Text(CaptureWords.all(group.drafts.length)),
              ),
            ),
        ],
      ),
    );
  }
}

/// The small button at a group's head: 選卡片, 都略過, or what pays the
/// invoices.
class _HeadButton extends StatelessWidget {
  const _HeadButton(this.label, this.onTap, {this.spoken});

  final String label;
  final VoidCallback onTap;

  /// [label] as a screen reader says it, where it alone does not tell.
  final String? spoken;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: Space.s2),
    child: TextButton(
      onPressed: onTap,
      style: wordButton(
        PressColors.accent,
        fill: PressColors.raised,
        minimumSize: const Size(0, Controls.chip),
        radius: Radii.full,
        padding: const EdgeInsets.symmetric(horizontal: Space.s3),
      ),
      child: Text(
        label,
        semanticsLabel: spoken,
        style: const TextStyle(
          fontSize: TextSize.small,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}
