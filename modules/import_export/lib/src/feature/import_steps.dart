import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';

/// The three steps of an import, 選檔案, 核對 and 匯入, at the top of its
/// page: those done with a tick, the one at hand and those to come by
/// their number, lines between.
class ImportSteps extends StatelessWidget {
  const ImportSteps(this.now, {super.key});

  /// The step at hand, from 1.
  final int now;

  static const _names = ImportPageWords.steps;

  /// How wide a step's round is: its number grows with the phone's text.
  static double _round(BuildContext context) =>
      IconTile.inline * textGrowth(context);

  @override
  Widget build(BuildContext context) => Semantics(
    label: ImportPageWords.stepSaid(now),
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s1,
        Space.s5,
        Space.s3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, name) in _names.indexed) ...[
            if (i > 0) Expanded(child: _line(context, reached: i < now)),
            _step(context, i + 1, name),
          ],
        ],
      ),
    ),
  );

  Color _fill({required bool reached}) =>
      reached ? solidFill(AppColors.accent) : tintOf(AppColors.accent, 0.2);

  Widget _line(BuildContext context, {required bool reached}) => Padding(
    padding: EdgeInsets.only(top: _round(context) / 2 - 1.5),
    child: Container(
      height: 3,
      decoration: BoxDecoration(
        color: _fill(reached: reached),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
    ),
  );

  Widget _step(BuildContext context, int step, String name) {
    final reached = step <= now;
    final ink = reached ? solidInk(AppColors.accent) : AppColors.muted;
    return Column(
      children: [
        Container(
          width: _round(context),
          height: _round(context),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _fill(reached: reached),
          ),
          child: step < now
              ? GlyphIcon(Glyph.check, size: 12, color: ink, tinted: false)
              : Text(
                  '$step',
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
        ),
        const SizedBox(height: Space.s1),
        Text(
          name,
          style: TextStyle(
            fontSize: TextSize.caption,
            fontWeight: FontWeight.w700,
            color: step == now ? AppColors.accent : AppColors.muted,
          ),
        ),
      ],
    );
  }
}
