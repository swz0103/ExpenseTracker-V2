import 'package:flutter/material.dart';

import 'package:design/components/one_line.dart';
import 'package:design/app_mark.dart';
import 'package:design/keys.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

/// Draws the app's mark on its paper over everything the app shows,
/// sheets and dialogs included, while [covered]: the ledger may not be
/// seen (the lock gate says when). What is under it then takes no taps
/// and is not read out. Put above every route (MaterialApp's builder).
/// [note], when there is one, says under the mark why it stays (a lock
/// that waits for a reset of the keys, review 141 LOW-4).
class LockCover extends StatelessWidget {
  const LockCover({
    super.key,
    required this.covered,
    required this.child,
    this.note,
  });

  final bool covered;
  final Widget child;
  final String? note;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // The same wrappers covered or not, so the screens under keep
      // their state.
      ExcludeSemantics(
        excluding: covered,
        child: AbsorbPointer(absorbing: covered, child: child),
      ),
      if (covered)
        ColoredBox(
          key: Keys.lockCover,
          color: AppColors.paper,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppMark(size: 72),
                if (note case final note?)
                  Padding(
                    padding: const EdgeInsets.all(Space.s6),
                    child: Sentence(note),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}
