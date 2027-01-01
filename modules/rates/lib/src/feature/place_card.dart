import 'dart:math' as math;

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show currencyName;
import 'package:design/glyphs.dart';
import 'package:design/places/scene_view.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/rate_line.dart';
import '../model/words.dart';
import 'rate_move.dart';

/// A place's card: a postcard of it with its currency, what one unit of it
/// is worth, the very rate its 走勢 opens with, and at the right how far it
/// moved over the week. The [chosen] one,
/// which the two ends over the cards show, is the place at dusk, and says
/// that a tap goes on to its line over time.
class PlaceCard extends StatelessWidget {
  const PlaceCard({
    super.key,
    required this.code,
    required this.worth,
    required this.move,
    required this.chosen,
    required this.onTap,
    this.under = false,
  });

  final String code;

  /// What one unit of it is worth in NT$; null for no rate.
  final double? worth;
  final double? move;
  final bool chosen;
  final VoidCallback onTap;

  /// Whether the move has a line of its own under the figure
  /// ([movesUnder]).
  final bool under;

  /// How high the figure's line is, for its size.
  static const _line = 1.3;

  static const _figureStyle = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
    height: _line,
  );

  static const _padding = EdgeInsets.fromLTRB(
    Space.s3 - Space.half,
    Space.s2,
    Space.s2,
    0,
  );

  /// How high a card is: its lines over the picture, which stays.
  static double heightOf(BuildContext context, {bool under = false}) =>
      Space.s12 + (under ? 54 : 38) * textGrowth(context);

  /// Whether the moves of [places], what each is worth and how far it
  /// moved, go under their figures on cards [width] wide: with large text,
  /// or where one beside its figure would shrink it too far, as on a small
  /// phone. All of them do then, so the cards are alike.
  static bool movesUnder(
    BuildContext context,
    double width,
    Iterable<(double?, double?)> places,
  ) {
    if (largeText(context)) return true;
    final moves = [
      for (final (_, move) in places)
        if (move != null) RateMove.widthOf(context, move, TextSize.tiny),
    ];
    return !FigureFit(
      [for (final (worth, _) in places) _shown(worth)],
      _figureStyle,
      across: _padding.horizontal + Space.s1 + moves.fold(0, math.max),
    ).within(context, width, scale: FigureScale.beside);
  }

  static String _shown(double? worth) =>
      worth == null ? '—' : RateWords.rate(worth, RateScale.of(worth));

  @override
  Widget build(BuildContext context) {
    final colors = chosen ? SceneColors.chosen : SceneColors.plain;
    final name = currencyName(code);
    final worth = this.worth;
    final moved = switch (move) {
      final move? => RateMove(
        move,
        size: TextSize.tiny,
        color: chosen ? colors.figures : null,
      ),
      null => null,
    };
    return Pressable(
      child: TapArea(
        onTap: onTap,
        selected: chosen,
        label: RateWords.spokenCard(name, worth, move),
        // Chosen already, a tap opens its line over time.
        tapHint: chosen ? RateLineWords.title : null,
        child: SizedBox(
          height: heightOf(context, under: under),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.large),
            child: SceneView(
              code,
              chosen: chosen,
              child: Padding(
                padding: _padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OneLine(
                      worth == null
                          ? name
                          : RateWords.named(name, RateScale.of(worth)),
                      style: TextStyle(
                        fontSize: TextSize.small,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: colors.words,
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(child: _figure(context, colors.figures)),
                        if (!under && moved != null) ...[
                          const SizedBox(width: Space.s1),
                          moved,
                        ],
                      ],
                    ),
                    if (under && moved != null) moved,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The rate, as high as a figure at its full size, so a long one, made smaller, stands level with its neighbours.
  Widget _figure(BuildContext context, Color color) => SizedBox(
    height: drawnSize(context, TextSize.heading * _line),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(_shown(worth), style: _figureStyle.copyWith(color: color)),
    ),
  );
}

/// The last card, which picks the places shown.
class AddPlaceCard extends StatelessWidget {
  const AddPlaceCard({super.key, required this.onTap, this.under = false});

  final VoidCallback onTap;

  /// As the cards beside it ([PlaceCard.under]).
  final bool under;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: PlaceCard.heightOf(context, under: under),
    child: MergeSemantics(
      child: Semantics(
        button: true,
        child: GroupBox(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: Space.s1),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: IconTile.row,
                height: IconTile.row,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tintOf(AppColors.accent, 0.3),
                ),
                child: const GlyphIcon(
                  Glyph.add,
                  size: 16,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(height: Space.s1),
              const OneLine(
                RateWords.add,
                alignment: Alignment.center,
                style: TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
