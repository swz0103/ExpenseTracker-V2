import 'package:flutter/material.dart';

import 'package:design/theme.dart';
import 'package:design/components.dart';
import 'package:design/spacing.dart';

import 'compose_widgets.dart';

// A row of choices that slides sideways, its last ones pinned.

/// A row of [ChoiceStripItem]s that slides sideways, with [pinned] kept still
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
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: items),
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
            ...still,
          ],
        ],
      ),
    );
  }
}
