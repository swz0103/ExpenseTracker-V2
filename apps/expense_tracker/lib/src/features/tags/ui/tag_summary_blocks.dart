import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/design_system.dart';
import 'package:design/theme.dart';

import '../../../core/messages/tags_messages.dart';
import '../model/tag_summary.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';

/// The colour of 標籤 where there is no one tag's to take.
const tagColor = Palette.gold;

/// A tag as a big card in its colour: its days, the total spent, a day's
/// spending and how many entries, and a bar of its categories with each
/// one's share. On 標籤與商家 it is the latest tag's, with 最近 and the
/// name; on the tag's own page it carries the ⋯ menu instead.
class TagSummaryCard extends StatelessWidget {
  const TagSummaryCard({
    super.key,
    required this.project,
    required this.shown,
    required this.today,
    required this.colorOf,
    this.recent = false,
    this.onTap,
    this.menu,
  });

  final TagSummary project;

  /// The amounts as the book shows them, dots while they are hidden.
  final Shown shown;
  final DateTime today;

  /// The colour of a category, by its name.
  final Color Function(String category) colorOf;

  /// The cover of 標籤與商家: 最近 and the tag's name.
  final bool recent;
  final VoidCallback? onTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final color = nameColor(project.tag);
    const tint = 0.4;
    final ink = deepOf(color, tint);
    final parts = project.byCategory;
    final spent = project.spent;
    final card = Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s3,
        Space.s4,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.extraLarge),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tintOf(color, tint), tintOf(color, 0.2)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The figures beside the ⋯ menu, not under it: it is taller than
          // the line of days, which left a gap over the total.
          if (menu case final menu?)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _figures(ink)),
                menu,
              ],
            )
          else
            _figures(ink),
          if (parts.isNotEmpty && spent > 0) ...[
            const SizedBox(height: Space.s3),
            TagCategoryShares(
              categories: [
                for (final (name, amount) in parts)
                  (name, amount, colorOf(name)),
              ],
              spent: spent,
              ink: ink,
            ),
          ],
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) return card;
    return ReadAsButton(
      label: _spoken(),
      onTap: tap,
      child: Pressable(
        depth: 0.98,
        child: GestureDetector(onTap: tap, child: card),
      ),
    );
  }

  /// The days, the total, and a day's with how many entries.
  Widget _figures(Color ink) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TagSummaryHeading(project: project, recent: recent, today: today),
      const SizedBox(height: Space.s1),
      OneLine(
        shown.money(project.spent),
        semanticsLabel: spokenTotal(project, shown),
        style: const TextStyle(
          fontSize: TextSize.big,
          fontWeight: FontWeight.w800,
        ),
      ),
      KeepFigures(
        child: Text(
          '${project.days > 1 ? '${TagsWords.aDay(shown.money(project.perDay))} · ' : ''}'
          '${countOf(project.entries.length, CountUnit.entries)}',
          style: TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
      ),
    ],
  );

  /// The cover in one sentence: the tag, its days, what it came to, a
  /// day's, how many entries and its largest categories.
  String _spoken() => [
    TagsWords.recentSpoken(TagsWords.tag(project.tag)),
    tagDays(project, today),
    spokenTotal(project, shown),
    if (project.days > 1)
      TagsWords.aDay(shown.spoken(project.perDay, sense: AmountSense.plain)),
    countOf(project.entries.length, CountUnit.entries),
    if (project.spent > 0)
      for (final (name, amount) in project.byCategory.take(shownCategories))
        '$name ${wholePercent(amount, project.spent)}',
  ].join('，');
}

/// What a tag came to, in words: spent, or given back when its refunds
/// were more.
String spokenTotal(TagSummary project, Shown shown) => shown.spoken(
  project.spent,
  sense: project.spent < 0 ? AmountSense.refund : AmountSense.spending,
);

/// The days of [project]: its one day, or the first to the last and how
/// many, each with its year outside [today]'s.
String tagDays(TagSummary project, DateTime today) => project.from == project.to
    ? formatDay(project.from, today: today)
    : '${formatDayRange(project.from, project.to, today: today)} · '
          '${countOf(project.days, CountUnit.days)}';

/// How many of a tag's categories are named under the bar of all.
const shownCategories = 5;

/// The top of a tag's summary card: 最近, the tag's days and its name on
/// the cover of 標籤與商家; the days alone on the tag's own page.
class TagSummaryHeading extends StatelessWidget {
  const TagSummaryHeading({
    super.key,
    required this.project,
    required this.recent,
    required this.today,
  });

  final TagSummary project;

  /// Today, so the days carry their years outside this one.
  final DateTime today;

  /// The cover of 標籤與商家: 最近 and the tag's name.
  final bool recent;

  @override
  Widget build(BuildContext context) {
    final color = nameColor(project.tag);
    final ink = deepOf(color);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (recent)
          Row(
            children: [
              Flexible(
                child: Text(
                  TagsWords.tag(project.tag),
                  style: TextStyle(
                    fontSize: TextSize.large,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(width: Space.s2),
              _RecentBadge(color: color),
            ],
          ),
        Text(
          // How many days they are is on the tag's own page.
          recent
              ? formatDayRange(project.from, project.to, today: today)
              : tagDays(project, today),
          style: TextStyle(
            fontSize: recent ? TextSize.small : TextSize.body,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
      ],
    );
  }
}

/// 最近: a small solid label in the tag's colour, beside its name.
class _RecentBadge extends StatelessWidget {
  const _RecentBadge({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s2,
        vertical: Space.half,
      ),
      decoration: BoxDecoration(
        color: solidFill(color),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Text(
        TagsWords.recent,
        style: TextStyle(
          fontSize: TextSize.caption,
          fontWeight: FontWeight.w800,
          color: solidInk(color),
        ),
      ),
    );
  }
}

/// What a tag was spent on: a thin bar of its categories, each as wide
/// as its share of [spent] in its colour, and under it the five largest,
/// each with a dot in its colour, its name and its share.
class TagCategoryShares extends StatelessWidget {
  const TagCategoryShares({
    super.key,
    required this.categories,
    required this.spent,
    required this.ink,
  });

  /// Each category's name, what was spent on it and its colour, largest
  /// first.
  final List<(String, int, Color)> categories;
  final int spent;

  /// The colour of the names, the tag's deep colour.
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.extraSmall),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                for (final (i, (_, amount, color)) in categories.indexed) ...[
                  if (i > 0) const SizedBox(width: Space.half),
                  Expanded(
                    flex: (amount * 1000 ~/ spent).clamp(1, 1000),
                    child: ColoredBox(
                      color: markOf(color),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.s2),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            for (final (name, amount, color) in categories.take(
              shownCategories,
            ))
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: markOf(color),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: Space.s2),
                  Text(
                    '$name ${wholePercent(amount, spent)}',
                    style: TextStyle(
                      fontSize: TextSize.small,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
