import 'dart:math' as math;

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

/// The top of one day's card of the lines read: the day and how many
/// lines, a tap on which folds them away or brings them back. The lines
/// follow as slices of the card ([DayLine]), so of a long file only those
/// on screen are built.
class DayHead extends StatelessWidget {
  const DayHead({
    super.key,
    required this.day,
    required this.count,
    required this.open,
    required this.onTap,
  });

  final DateTime day;
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s2),
    child: GroupBox(padding: EdgeInsets.zero, bottom: !open, child: _head()),
  );

  Widget _head() {
    final words = formatMEd(day);
    final lines = countOf(count, CountUnit.entries);
    return Semantics(
      button: true,
      expanded: open,
      onTap: onTap,
      label: '$words，$lines',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s4),
            child: Row(
              children: [
                Text(
                  words,
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: Space.s2),
                Expanded(child: Text(lines, style: mutedSmall)),
                Transform.rotate(
                  angle: open ? math.pi / 2 : 0,
                  child: const GlyphIcon(
                    Glyph.next,
                    size: 16,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One line under its [DayHead], [last] with the card's bottom corners.
class DayLine extends StatelessWidget {
  const DayLine({super.key, required this.last, required this.child});

  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) => GroupBox(
    padding: EdgeInsets.zero,
    top: false,
    bottom: last,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1, indent: Space.s4, endIndent: Space.s4),
        child,
      ],
    ),
  );
}

/// One line of the file as it would be booked: its category's mark, the
/// shop over its category, its amount and a tick, all of it pressed to
/// tick it or leave it out; what is to be said of it on lines of its own,
/// and an offer of [change] under it.
class ImportRow extends StatelessWidget {
  const ImportRow({
    super.key,
    required this.mark,
    required this.title,
    required this.detail,
    required this.amount,
    required this.spoken,
    required this.tone,
    required this.ticked,
    required this.onTap,
    this.notes = const [],
    this.change,
  });

  /// The icon and colour of its category.
  final (Glyph, Color) mark;
  final String title;
  final String detail;
  final String amount;

  /// [amount] as a screen reader says it.
  final String spoken;

  /// The colour of [amount] when [ticked].
  final Color tone;
  final bool ticked;
  final VoidCallback onTap;

  /// Why the line is asked about, and how its worth was found.
  final List<String> notes;

  /// Another way to book the line: its words and what a tap does.
  final (String, VoidCallback)? change;

  @override
  Widget build(BuildContext context) {
    final change = this.change;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ToggleRow(
          value: ticked,
          onChanged: (_) => onTap(),
          label: [title, detail, spoken, ...notes].join('，'),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s4,
              vertical: Space.s2,
            ),
            child: _words(context),
          ),
        ),
        if (change != null)
          Padding(
            padding: const EdgeInsets.only(right: Space.s4),
            child: SmallLink(change.$1, change.$2),
          ),
      ],
    );
  }

  Widget _words(BuildContext context) {
    final (glyph, color) = mark;
    final paid = Text(
      amount,
      style: TextStyle(
        fontSize: TextSize.title,
        fontWeight: FontWeight.w600,
        color: ticked ? tone : AppColors.hint,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    // Large words leave the shop no room beside the amount: under it then.
    final under = largeText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            RoundIcon(glyph, color, size: IconTile.medium),
            const SizedBox(width: Space.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OneLine(
                    title,
                    style: const TextStyle(
                      fontSize: TextSize.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  OneLine(detail, style: mutedSmall),
                  if (under) paid,
                ],
              ),
            ),
            if (!under) ...[const SizedBox(width: Space.s2), paid],
            const SizedBox(width: Space.s2),
            TickSwitch(value: ticked, label: title, onChanged: (_) => onTap()),
          ],
        ),
        for (final note in notes)
          Padding(
            padding: const EdgeInsets.only(
              top: Space.half,
              left: IconTile.medium + Space.s3,
            ),
            child: Text(note, style: mutedSmall),
          ),
      ],
    );
  }
}
