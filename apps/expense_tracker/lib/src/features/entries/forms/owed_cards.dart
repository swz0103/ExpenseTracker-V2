import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/compose_messages.dart';

/// The sums someone still owes as cards to tick in a row that slides
/// sideways: each what it was for ([titleOf]), when, and what is left of
/// it; those in [paying] ticked. Nothing when they owe nothing.
class OwedCardRow extends StatelessWidget {
  const OwedCardRow({
    super.key,
    required this.sums,
    required this.titleOf,
    required this.paying,
    required this.color,
    required this.onToggle,
    required this.currency,
    required this.shown,
  });

  final List<(Entry, int)> sums;

  /// An amount as shown: dots while amounts are hidden (review 64, 4).
  final String Function(String amount) shown;

  /// The person's currency, what each sum left is kept in.
  final String currency;
  final String Function(Entry sum) titleOf;
  final Set<String> paying;
  final Color color;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    if (sums.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.s3),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (i, (e, left)) in sums.indexed) ...[
              if (i > 0) const SizedBox(width: Space.s2),
              OwedCard(
                title: titleOf(e),
                // What was owed from the start has no known day (R136-2),
                // and its title says it was owed from the start (R140-6).
                when: switch (TransferDrafts.lentOn(e)) {
                  null => null,
                  final day when e.group == null => formatMd(day),
                  final day => OwedWords.together(formatMd(day)),
                },
                amount: shown(amountIn(left, currency)),
                picked: paying.contains(e.id),
                color: color,
                onTap: () => onToggle(e.id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One sum someone still owes, as a card to tick: what it was for, when,
/// and what is left of it; ticked ones are what is being paid back.
class OwedCard extends StatelessWidget {
  const OwedCard({
    super.key,
    required this.title,
    required this.when,
    required this.amount,
    required this.picked,
    required this.color,
    required this.onTap,
  });

  final String title;

  /// When it was lent; null for what was owed from the start, whose
  /// title already says so (期初欠款) and whose day is not known (R140-6).
  final String? when;
  final String amount;
  final bool picked;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    return ReadAsButton(
      selected: picked,
      label: [title, ?when, amount].join('，'),
      onTap: onTap,
      child: TintedChip(
        color: color,
        picked: picked,
        radius: Radii.large,
        width: Controls.card,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.s3,
              Space.s2,
              Space.s2,
              Space.s2,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WholeText(
                        title,
                        style: TextStyle(
                          fontSize: TextSize.body,
                          fontWeight: FontWeight.w700,
                          color: pickedInk(color, picked: picked),
                        ),
                      ),
                      // Blank, not gone, so it is as tall as the others.
                      Text(
                        when ?? '',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: TextSize.tiny,
                          color: pickedInk(
                            color,
                            picked: picked,
                            rest: PressColors.quiet,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.half),
                      Text(
                        amount,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: TextSize.title,
                          fontWeight: FontWeight.w700,
                          color: TintedChip.inkOf(color, picked: picked),
                        ),
                      ),
                    ],
                  ),
                ),
                _TickMark(picked: picked, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The round mark in an [OwedCard]'s corner: white, or filled in
/// [color] with a ✓ in [solidInk] when [picked]; the ✓ alone on the dark
/// theme, where the whole card is filled.
class _TickMark extends StatelessWidget {
  const _TickMark({required this.picked, required this.color});

  final bool picked;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: picked ? solidFill(color) : AppColors.white,
      shape: BoxShape.circle,
    ),
    child: picked
        ? GlyphIcon(Glyph.check, size: 12, color: solidInk(color))
        : null,
  );
}
