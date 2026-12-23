import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/app_mark.dart';
import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

/// The paper a story is told on: the page's own ground with a thin edge,
/// the month and what it tells at the top, the app's name at the foot, so
/// it says where it is from once kept as a picture.
class StoryCard extends StatelessWidget {
  const StoryCard({
    super.key,
    required this.month,
    required this.title,
    required this.children,
  });

  final YearMonth month;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Space.s5),
    decoration: BoxDecoration(
      color: AppColors.paper,
      border: Border.all(color: AppColors.line),
      borderRadius: BorderRadius.circular(Radii.extraLarge),
    ),
    // As tall as the page, when what it tells is shorter: the foot stays
    // at the bottom.
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(formatYMMM(month.asUtcMidnight), style: mutedCaption),
            Semantics(header: true, child: Text(title, style: _title)),
            const SizedBox(height: Space.s4),
            ...children,
          ],
        ),
        const Padding(
          padding: EdgeInsets.only(top: Space.s4),
          child: _Foot(),
        ),
      ],
    ),
  );

  static const _title = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
  );
}

class _Foot extends StatelessWidget {
  const _Foot();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      ExcludeSemantics(child: AppMark(size: Space.s4)),
      SizedBox(width: Space.s1),
      Text(Words.appName, style: mutedCaption),
    ],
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
