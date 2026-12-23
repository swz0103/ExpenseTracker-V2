import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/recap.dart';
import '../model/words.dart';
import 'recap_looks.dart';
import 'story_card.dart';

/// 最多花在: the category most was spent on, as that many bowls of lunch
/// or, with no lunches written down to go by, as its part of a hundred;
/// then the next three.
class MostCard extends StatelessWidget {
  const MostCard({
    super.key,
    required this.scope,
    required this.month,
    required this.story,
  });

  final RecapScope scope;
  final YearMonth month;
  final MostStory story;

  @override
  Widget build(BuildContext context) {
    final color = scope.colorOf(story.name);
    return StoryCard(
      month: month,
      title: RecapWords.most,
      color: color,
      head: [
        MergeSemantics(
          child: Row(
            children: [
              SquareIcon(scope.glyphOf(story.name), color),
              const SizedBox(width: Space.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OneLine(
                      story.name,
                      style: const TextStyle(
                        fontSize: TextSize.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    StoryFigure(
                      scope.money(story.spent),
                      spoken: scope.spoken(story.spent),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
      children: [
        GroupBox(
          child: switch (story.lunches) {
            final lunches? => _Lunches(
              scope: scope,
              lunches: lunches,
              color: color,
            ),
            null => _OfHundred(part: story.ofHundred, color: color),
          },
        ),
        if (story.next.isNotEmpty) ...[
          const StoryLabel(RecapWords.next),
          SmallCards([
            for (final (name, amount) in story.next)
              SmallCard(
                color: scope.colorOf(name),
                lead: GlyphIcon(
                  scope.glyphOf(name),
                  size: IconTile.inline,
                  color: scope.colorOf(name),
                ),
                title: name,
                detail: scope.money(amount),
                spoken: scope.spoken(amount),
              ),
          ]),
        ],
      ],
    );
  }
}

const _said = TextStyle(fontSize: TextSize.title, fontWeight: FontWeight.w700);

/// As many bowls as lunches it comes to, a bowl for several when they
/// would not fit.
class _Lunches extends StatelessWidget {
  const _Lunches({
    required this.scope,
    required this.lunches,
    required this.color,
  });

  final RecapScope scope;
  final Lunches lunches;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final (:bowls, :each) = bowlsFor(lunches.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(RecapWords.lunches(lunches.count), style: _said),
        const SizedBox(height: Space.s2),
        ExcludeSemantics(
          child: Column(
            children: [
              for (var row = 0; row < bowls; row += _bowlsAcross)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.half / 2),
                  child: Row(
                    children: [
                      for (var i = row; i < row + _bowlsAcross; i++)
                        Expanded(
                          child: i < bowls
                              ? GlyphIcon(
                                  Glyph.food,
                                  size: IconTile.inline,
                                  color: color,
                                )
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.s2),
        KeepFigures(
          child: Text(
            RecapWords.together([
              if (each > 1) RecapWords.eachBowlIs(each),
              RecapWords.lunchEach(scope.money(lunches.each)),
            ]),
            style: mutedSmall,
          ),
        ),
      ],
    );
  }
}

/// How many bowls [lunches] are drawn as, at most fifty: one for each, or
/// for every 2, 5, 10 and so on.
@visibleForTesting
({int bowls, int each}) bowlsFor(int lunches) {
  var each = 1;
  for (var i = 0; lunches > each * _mostBowls; i++) {
    each = each * (i % 3 == 1 ? 5 : 4) ~/ 2;
  }
  return (bowls: (lunches / each).round(), each: each);
}

const _mostBowls = 50;

/// Ten to a row, as wide as the card: easy to count, and even at its
/// right edge.
const _bowlsAcross = 10;

/// A hundred squares, the part of every hundred dollars that went there
/// filled.
class _OfHundred extends StatelessWidget {
  const _OfHundred({required this.part, required this.color});

  final int part;
  final Color color;

  static const _square = 16.0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(RecapWords.ofHundred(part), style: _said),
      const SizedBox(height: Space.s2),
      ExcludeSemantics(
        child: Column(
          children: [
            for (var row = 0; row < 10; row++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = row * 10; i < row * 10 + 10; i++)
                    Container(
                      width: _square,
                      height: _square,
                      margin: const EdgeInsets.all(Space.half / 2),
                      decoration: BoxDecoration(
                        color: i < part ? markOf(color) : trackOf(color, 0.2),
                        borderRadius: BorderRadius.circular(Radii.extraSmall),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}
