import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/app_mark.dart';
import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

/// A story as every card tells it: what it comes down to on a tint of
/// [color], with what is told, whose app it is from and the month over it
/// ([head]), and the rest ([children]) under that on the page itself.
///
/// No paper of its own with an edge around it, as before 2026-12-22: on
/// the page's own ground the edge was all there was to see, and a short
/// story left half of it empty.
class StoryCard extends StatelessWidget {
  const StoryCard({
    super.key,
    required this.month,
    required this.title,
    required this.color,
    required this.head,
    required this.children,
  });

  final YearMonth month;
  final String title;
  final Color color;
  final List<Widget> head;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      ColorCard(
        color: color,
        radius: Radii.largeIncreased,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: TextSize.title,
                        fontWeight: FontWeight.w800,
                        color: deepOf(color),
                      ),
                    ),
                  ),
                ),
                _From(month),
              ],
            ),
            const SizedBox(height: Space.s1),
            ...head,
          ],
        ),
      ),
      const SizedBox(height: Space.s3),
      ...children,
    ],
  );
}

/// Whose app it is from and of which month, on the card itself for once
/// it is kept as a picture: the app's mark in place of its name, which a
/// screen reader says, and 2026/9.
class _From extends StatelessWidget {
  const _From(this.month);

  final YearMonth month;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${Words.appName}，${formatYMMM(month.asUtcMidnight)}',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppMark(size: Space.s4),
        const SizedBox(width: Space.s1),
        Text(formatYM(month.asUtcMidnight), style: mutedCaption),
      ],
    ),
  );
}

/// The one figure a card is about, in the largest size a page uses.
class StoryFigure extends StatelessWidget {
  const StoryFigure(this.text, {super.key, this.spoken, this.color});

  final String text;

  /// What a screen reader says for it.
  final String? spoken;
  final Color? color;

  @override
  Widget build(BuildContext context) => OneLine(
    text,
    semanticsLabel: spoken,
    style: TextStyle(
      fontSize: TextSize.hero,
      fontWeight: FontWeight.w800,
      color: color,
    ),
  );
}

/// The one a card is about at the left, its [figure] at the right; under
/// the name when both do not fit on a line.
class StoryNamed extends StatelessWidget {
  const StoryNamed(this.name, {super.key, required this.figure, this.lead});

  final String name;
  final StoryFigure figure;

  /// A mark before the name.
  final Widget? lead;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: [
        if (lead case final lead?) ...[lead, const SizedBox(width: Space.s2)],
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.s2,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w700,
                ),
              ),
              figure,
            ],
          ),
        ),
      ],
    ),
  );
}

/// A small card for the ones after the first: [title], and [detail] under
/// it, on a tint of [color].
class SmallCard extends StatelessWidget {
  const SmallCard({
    super.key,
    required this.color,
    required this.title,
    required this.detail,
    this.spoken,
    this.lead,
  });

  final Color color;
  final String title;
  final String detail;

  /// What a screen reader says for [detail].
  final String? spoken;

  /// A mark over the words.
  final Widget? lead;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      padding: const EdgeInsets.all(Space.s3),
      decoration: BoxDecoration(
        color: tintOf(color),
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (lead case final lead?) ...[
            Align(alignment: AlignmentDirectional.centerStart, child: lead),
            const SizedBox(height: Space.s1),
          ],
          OneLine(
            title,
            style: const TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
            ),
          ),
          OneLine(detail, semanticsLabel: spoken, style: mutedSmall),
        ],
      ),
    ),
  );
}

/// [cards] side by side in equal parts, or one under another when the
/// phone's text is too large for that.
class SmallCards extends StatelessWidget {
  const SmallCards(this.cards, {super.key});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    if (largeText(context)) return Sections(cards, gap: Space.s2);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, card) in cards.indexed) ...[
            if (i > 0) const SizedBox(width: Space.s2),
            Expanded(child: card),
          ],
        ],
      ),
    );
  }
}
