import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/recap.dart';
import '../model/words.dart';
import 'recap_looks.dart';
import 'story_card.dart';

/// 跟上月比: what cost less on a green card and what cost more on a red
/// one, each with its total, and the sum that takes last month to this. A
/// side with nothing in it is not shown.
class VersusCard extends StatelessWidget {
  const VersusCard({
    super.key,
    required this.scope,
    required this.month,
    required this.story,
  });

  final RecapScope scope;
  final YearMonth month;
  final VersusStory story;

  @override
  Widget build(BuildContext context) {
    final change = story.now - story.before;
    return StoryCard(
      month: month,
      title: RecapWords.versus,
      color: AppColors.accent,
      head: [
        if (change == 0)
          const StoryFigure(RecapWords.spentSame)
        else
          StoryNamed(
            change < 0 ? RecapWords.spentLess : RecapWords.spentMore,
            figure: StoryFigure(
              scope.money(change.abs()),
              spoken: scope.spoken(change.abs()),
              color: deepOf(
                change < 0 ? AppColors.positive : AppColors.negative,
              ),
            ),
          ),
      ],
      children: [
        if (story.less.isNotEmpty) ...[
          _Side(
            scope: scope,
            title: RecapWords.less,
            total: story.lessBy,
            changes: story.less,
            color: AppColors.positive,
          ),
          const SizedBox(height: Space.s3),
        ],
        if (story.more.isNotEmpty) ...[
          _Side(
            scope: scope,
            title: RecapWords.more,
            total: story.moreBy,
            changes: story.more,
            color: AppColors.negative,
          ),
          const SizedBox(height: Space.s3),
        ],
        Semantics(
          label: RecapWords.spokenSum(
            scope.spoken(story.before),
            scope.spoken(story.lessBy),
            scope.spoken(story.moreBy),
            scope.spoken(story.now),
          ),
          excludeSemantics: true,
          child: Wrap(
            spacing: Space.s1,
            children: [
              for (final term in RecapWords.sum(
                scope.money(story.before),
                story.lessBy == 0 ? null : scope.money(story.lessBy),
                story.moreBy == 0 ? null : scope.money(story.moreBy),
                scope.money(story.now),
              ))
                Text(term, style: mutedSmall),
            ],
          ),
        ),
      ],
    );
  }
}

/// One way the spending went: its total, the largest changes, and the
/// rest of them as one line.
class _Side extends StatelessWidget {
  const _Side({
    required this.scope,
    required this.title,
    required this.total,
    required this.changes,
    required this.color,
  });

  final RecapScope scope;
  final String title;
  final int total;
  final List<SpendingChange> changes;

  final Color color;

  static const _shown = 3;

  @override
  Widget build(BuildContext context) {
    // A single one left over is named rather than counted.
    final shown = changes.length <= _shown + 1 ? changes.length : _shown;
    final rest = changes.skip(shown);
    return Container(
      padding: const EdgeInsets.all(Space.s3),
      decoration: BoxDecoration(
        color: tintOf(color, 0.14),
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _line(
            title,
            total,
            style: TextStyle(
              fontSize: TextSize.body,
              fontWeight: FontWeight.w800,
              color: deepOf(color),
            ),
          ),
          for (final change in changes.take(shown)) ...[
            const SizedBox(height: Space.s1),
            _line(change.category, change.by),
            if (change.once case (final what, final cost))
              KeepFigures(
                child: Text(
                  RecapWords.once(what, scope.money(cost)),
                  style: mutedCaption,
                ),
              ),
          ],
          if (rest.isNotEmpty) ...[
            const SizedBox(height: Space.s1),
            _line(
              RecapWords.otherKinds(rest.length),
              rest.fold(0, (sum, c) => sum + c.by),
            ),
          ],
        ],
      ),
    );
  }

  Widget _line(
    String name,
    int amount, {
    TextStyle style = const TextStyle(fontSize: TextSize.small),
  }) => MergeSemantics(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(name, style: style)),
        const SizedBox(width: Space.s2),
        Text(
          scope.money(amount),
          semanticsLabel: scope.spoken(amount),
          style: style.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}
