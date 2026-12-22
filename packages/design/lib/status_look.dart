/// How a status is shown: the app's statuses (its `status.dart`) and a
/// module's take this shape, with the one badge for those that ask for
/// attention.
library;

import 'package:flutter/widgets.dart';

import 'components/colours.dart';
import 'glyphs.dart';
import 'shape.dart';
import 'spacing.dart';
import 'theme.dart';

/// One status as it is shown: [words] on screen, in [color] with
/// [glyph], read out as [spoken]; [id] names the state for the home
/// widget, which shows the words it is given and colours by the id.
final class StatusLook {
  const StatusLook({
    required this.id,
    required this.words,
    required this.color,
    required this.glyph,
    this.alerts = false,
    String? spoken,
  }) : spoken = spoken ?? words;

  final String id;
  final String words;
  final Color color;
  final Glyph glyph;
  final String spoken;

  /// Whether the state asks for attention: the one treatment for it is
  /// the [StatusBadge].
  final bool alerts;
}

/// The one visual treatment of a status that asks for attention: its
/// words on a small block of its colour, in the ink that reads on it at
/// 4.5:1 ([chosenInk]: near black on gold), as large as the system's text
/// size makes them.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.look, {super.key});

  final StatusLook look;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s2,
        vertical: Space.half,
      ),
      decoration: BoxDecoration(
        color: chosenFill(look.color),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Text(
        look.words,
        semanticsLabel: look.spoken,
        style: TextStyle(
          fontSize: TextSize.caption,
          fontWeight: FontWeight.w800,
          color: chosenInk(look.color),
        ),
      ),
    );
  }
}
