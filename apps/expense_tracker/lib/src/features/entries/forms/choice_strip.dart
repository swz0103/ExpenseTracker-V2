import 'package:flutter/material.dart';

import 'package:design/theme.dart';
import 'package:design/components.dart';
import 'package:design/spacing.dart';

import 'compose_widgets.dart';

// A row of choices that slides sideways, its last ones pinned.

/// A row of [ChoiceStripItem]s, sharing the width when all fit and sliding
/// sideways when not, with [pinned] kept still
/// at its right end after a thin line, so they are never pushed out of
/// view.
/// With large text, the choices are a list two to a row instead.
class ChoiceStrip extends StatelessWidget {
  const ChoiceStrip({super.key, required this.items, this.pinned = const []});

  final List<Widget> items;
  final List<Widget> pinned;

  @override
  Widget build(BuildContext context) {
    final still = pinned;
    // With large text, a list two to a row, each choice's whole name
    // beside its mark (A11Y-01); [pinned] the last of it.
    if (largeText(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.s2),
        child: Column(
          children: CardGrid.rowsOf([...items, ...still], gap: Space.s2),
        ),
      );
    }
    // The thin line before [pinned].
    const line = 1 + 2 * Space.s1;
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: LayoutBuilder(
        builder: (context, room) {
          // All of them in sight when each has its square's width: the
          // width shared, nothing to slide (the category row's five and
          // 拆分 on a phone 360 wide).
          final all = items.length + still.length;
          final whole =
              room.maxWidth - (still.isEmpty ? 0 : line) >=
              all * ChoiceStripItem.least;
          Widget share(Widget item) => Expanded(child: Center(child: item));
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (whole)
                ...items.map(share)
              else
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: items,
                    ),
                  ),
                ),
              if (still.isNotEmpty) ...[
                // Centred on the 50 dp squares beside it, not on their words.
                Container(
                  width: 1,
                  height: 34,
                  margin: const EdgeInsets.only(
                    top: Space.s2,
                    left: Space.s1,
                    right: Space.s1,
                  ),
                  color: AppColors.line,
                ),
                if (whole) ...still.map(share) else ...still,
              ],
            ],
          );
        },
      ),
    );
  }
}
