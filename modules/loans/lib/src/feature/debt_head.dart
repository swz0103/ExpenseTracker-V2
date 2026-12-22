import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';

/// The top of a person's or a loan's page, in the middle with no card
/// under it, as a card's page has its statement: a mark or none, what the
/// figure is, the figure, and one line more on a tint of [color]; read
/// out in one breath.
class DebtHead extends StatelessWidget {
  const DebtHead({
    super.key,
    required this.color,
    this.mark,
    required this.label,
    required this.value,
    required this.spoken,
    required this.ink,
    this.note,
    this.noteSpoken,
  });

  final Color color;
  final Widget? mark;
  final String label;
  final String value;

  /// [value] as a screen reader says it.
  final String spoken;

  /// The figure's colour: green for what comes back, red for what is
  /// owed.
  final Color ink;
  final String? note;

  /// [note] as a screen reader says it, when it holds an amount.
  final String? noteSpoken;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s2),
      child: Column(
        children: [
          if (mark case final mark?) ...[
            // The letter of the name in the page's title: not read again.
            ExcludeSemantics(child: mark),
            const SizedBox(height: Space.s2),
          ],
          OneLine(
            label,
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: deepOf(color),
            ),
          ),
          OneLine(
            value,
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            semanticsLabel: spoken,
            style: TextStyle(
              fontSize: TextSize.big,
              fontWeight: FontWeight.w800,
              height: 1.15,
              color: ink,
            ),
          ),
          if (note case final note?) ...[
            const SizedBox(height: Space.s2),
            DecoratedBox(
              decoration: BoxDecoration(
                color: tintOf(color, 0.3),
                borderRadius: BorderRadius.circular(Radii.small),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.s2,
                  vertical: Space.half,
                ),
                child: KeepFigures(
                  textAlign: TextAlign.center,
                  child: Text(
                    note,
                    semanticsLabel: noteSpoken,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: TextSize.small,
                      fontWeight: FontWeight.w600,
                      color: deepOf(color),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
