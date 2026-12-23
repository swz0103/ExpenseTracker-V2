import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show ratioWholePercent;
import 'package:design/month_grid.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/recap.dart';
import '../model/words.dart';
import 'jar.dart';
import 'recap_looks.dart';
import 'story_card.dart';

/// 存下多少: what was left of the month, a jar filled as far as that is of
/// the income with last month's level dashed across it, and the month's
/// days, those written down on filled.
class SavedCard extends StatelessWidget {
  const SavedCard({
    super.key,
    required this.scope,
    required this.month,
    required this.story,
  });

  final RecapScope scope;
  final YearMonth month;
  final SavedStory story;

  @override
  Widget build(BuildContext context) {
    final now = story.now;
    final short = now.left < 0;
    final color = short ? AppColors.negative : AppColors.positive;
    return StoryCard(
      month: month,
      title: RecapWords.saved,
      color: color,
      head: [
        if (short) Text(RecapWords.overspent(month.month), style: mutedSmall),
        StoryFigure(
          scope.money(now.left.abs()),
          spoken: scope.spoken(now.left.abs()),
          color: deepOf(color),
        ),
        KeepFigures(
          child: Text(
            RecapWords.flow(scope.money(now.income), scope.money(now.expense)),
            semanticsLabel: RecapWords.flow(
              scope.spoken(now.income),
              scope.spoken(now.expense),
            ),
            style: mutedSmall,
          ),
        ),
      ],
      children: [
        GroupBox(child: _jar()),
        const SizedBox(height: Space.s3),
        GroupBox(child: _days()),
      ],
    );
  }

  Widget _days() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        RecapWords.daysKept(story.now.days.length, month.days),
        style: const TextStyle(
          fontSize: TextSize.body,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: Space.s1),
      // The line above says it; the days one by one would be thirty stops
      // to a screen reader.
      ExcludeSemantics(
        child: MonthGrid(
          year: month.year,
          month: month.month,
          day: (day) => _Day(day, kept: story.now.days.contains(day)),
        ),
      ),
    ],
  );

  Widget _jar() {
    final kept = story.now.kept;
    final before = story.before.kept;
    return Row(
      children: [
        Jar(share: kept ?? 0, before: before),
        const SizedBox(width: Space.s5),
        Expanded(
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kept == null)
                  const Text(RecapWords.noIncome, style: mutedSmall)
                else ...[
                  const Text(RecapWords.ofIncome, style: mutedSmall),
                  OneLine(
                    ratioWholePercent(kept),
                    style: const TextStyle(
                      fontSize: TextSize.big,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
                if (before != null) ...[
                  const SizedBox(height: Space.s2),
                  LegendKey(
                    AppColors.ink,
                    RecapWords.lastMonth(ratioWholePercent(before)),
                    line: true,
                    dashed: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A day of the month: on a round tint when something was written down.
class _Day extends StatelessWidget {
  const _Day(this.day, {required this.kept});

  final int day;
  final bool kept;

  static const _size = 26.0;

  @override
  Widget build(BuildContext context) {
    final mark = badgeOf(AppColors.positive);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.half),
      child: Center(
        child: Container(
          constraints: BoxConstraints(
            minWidth: _size * textGrowth(context),
            minHeight: _size * textGrowth(context),
          ),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            shape: const CircleBorder(),
            color: kept ? mark.ground : null,
          ),
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: TextSize.caption,
              fontWeight: kept ? FontWeight.w700 : FontWeight.w400,
              color: kept ? mark.words : AppColors.faint,
            ),
          ),
        ),
      ),
    );
  }
}
