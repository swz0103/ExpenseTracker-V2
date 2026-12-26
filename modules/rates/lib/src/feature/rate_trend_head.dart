import 'package:design/design_system.dart';
import 'package:design/places/scene_view.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:flutter/widgets.dart';

import '../calc/rate_line.dart';
import '../model/words.dart';
import 'rate_move.dart';

/// A currency's postcard, wide, with what one unit of it is [worth] and
/// how far that moved over the week.
class RateTrendHead extends StatelessWidget {
  const RateTrendHead({
    super.key,
    required this.code,
    required this.name,
    required this.worth,
    required this.move,
  });

  final String code;
  final String name;

  /// Null for no rate.
  final double? worth;
  final double? move;

  @override
  Widget build(BuildContext context) {
    const colors = SceneColors.plain;
    final worth = this.worth;
    final move = this.move;
    final scale = worth == null ? null : RateScale.of(worth);
    final small = TextStyle(
      fontSize: TextSize.small,
      fontWeight: FontWeight.w600,
      color: colors.words,
    );
    return MergeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
        child: SceneView(
          code,
          wide: true,
          child: SizedBox(
            // Its three lines over the picture, which stays.
            height: Space.s16 + 84 * textGrowth(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.s5,
                Space.s3,
                Space.s4,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OneLine(
                    scale == null ? name : RateWords.unit(name, scale),
                    style: small.copyWith(
                      fontSize: TextSize.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  FittedBox(
                    child: Text(
                      worth == null || scale == null
                          ? '—'
                          : RateWords.rate(worth, scale),
                      style: TextStyle(
                        fontSize: TextSize.hero,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        color: colors.figures,
                      ),
                    ),
                  ),
                  if (move != null)
                    Semantics(
                      label: RateWords.spokenMove(move),
                      excludeSemantics: true,
                      child: Row(
                        children: [
                          Text(RateWords.overWeek, style: small),
                          const SizedBox(width: Space.s2),
                          RateMove(move, size: TextSize.small),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
