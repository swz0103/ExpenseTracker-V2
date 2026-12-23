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
/// does not know, [onPickCard] asks which it is; what could not be read is
/// shown as it was written, and [onSkip] leaves all of it out.
class CaptureGroupCard extends StatelessWidget {
  const CaptureGroupCard({
    super.key,
    required this.scope,
    required this.group,
    required this.ticked,
    required this.onTick,
    required this.onOpen,
    required this.onPickCard,
    required this.onSkip,
  });

  final CapturesScope scope;
  final CaptureGroup group;

  /// The ids of the captures ticked.
  final Set<String> ticked;
  final ValueChanged<CaptureDraft> onTick;
  final ValueChanged<CaptureDraft> onOpen;
  final VoidCallback onPickCard;
  final VoidCallback onSkip;

  (Glyph, Color) get _look => switch (group.card) {
    final card? => scope.looks.cardLook(scope.page.book, card.id),
    null => (group.unread ? Glyph.info : Glyph.card, AppColors.muted),
  };

  String get _name {
    if (group.unread) return CaptureWords.unread;
    if (group.card case final card?) return card.name;
    return switch (group.digits) {
      final digits? => CaptureWords.lastFour(digits),
      null => CaptureWords.noCard,
    };
  }

  /// What the group's own button does; none on a card the book knows. A
  /// message that named no card has no digits to know one by.
  Widget? get _button {
    if (group.card != null) return null;
    return group.unread || group.digits == null
        ? _HeadButton(CaptureWords.skipAll, onSkip)
        : _HeadButton(CaptureWords.pickCard, onPickCard);
  }

  Widget _row(CaptureDraft draft) {
    final capture = draft.capture;
    final id = capture.id;
    final shop = shopOf(capture, known: draft.entry.merchant);
    final when = whenOf(capture, scope.page.book.today);
    final said = draft.like ? CaptureWords.like : draft.entry.category;
    if (capture.text case final text?) {
      return CaptureRow(
        key: ValueKey('capture:$id'),
        mark: _look,
        title: shop,
        line: TextSpan(text: text),
        spoken: CaptureWords.spokenLine([shop, when, text]),
        onTap: () => onOpen(draft),
      );
    }
    return CaptureRow(
      key: ValueKey('capture:$id'),
      mark: scope.looks.categoryLook(scope.page.book, draft.entry.category),
      title: shop,
      line: TextSpan(
        text: draft.like ? CaptureWords.line([when, '']) : null,
        children: [
          draft.like
              ? TextSpan(
                  text: said,
                  style: const TextStyle(
                    color: AppColors.goldText,
                    fontWeight: FontWeight.w700,
                  ),
                )
              : TextSpan(text: CaptureWords.line([when, said])),
        ],
      ),
      spoken: CaptureWords.spokenLine([
        shop,
        scope.spoken(capture.amount),
        when,
        said,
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
          for (final (i, draft) in group.drafts.indexed) ...[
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
              child: _row(draft),
            ),
          ],
        ],
      ),
    );
  }
}

/// The small button at a group's head: 選卡片, or 都略過.
class _HeadButton extends StatelessWidget {
  const _HeadButton(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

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
        style: const TextStyle(
          fontSize: TextSize.small,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}
