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
/// [color], with the month, what is told and whose app it is from over it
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatYMMM(month.asUtcMidnight),
                        style: mutedCaption,
                      ),
                      Semantics(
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
                    ],
                  ),
                ),
                const _From(),
              ],
            ),
            const SizedBox(height: Space.s3),
            ...head,
          ],
        ),
      ),
      const SizedBox(height: Space.s3),
      ...children,
    ],
  );
}

/// Whose app it is from, said on the card itself for once it is kept as a
/// picture.
class _From extends StatelessWidget {
  const _From();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(child: AppMark(size: Space.s4)),
      SizedBox(width: Space.s1),
      Text(Words.appName, style: mutedCaption),
    ],
  );
}

/// What the smaller cards under it are ([SmallCards]): the next ones, the
/// other goals.
class StoryLabel extends StatelessWidget {
  const StoryLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s4, bottom: Space.s2),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: TextSize.body,
        fontWeight: FontWeight.w800,
      ),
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
