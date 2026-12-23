import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';

/// The icons a goal may take, as many to a row as fit at 48 dp each,
/// spread across the width.
class GoalIconChoice extends StatelessWidget {
  const GoalIconChoice({
    super.key,
    required this.glyphOf,
    required this.color,
    required this.chosen,
    required this.onChosen,
  });

  final Glyph Function(String icon) glyphOf;
  final Color color;
  final String chosen;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s3),
    child: LayoutBuilder(
      builder: (context, box) {
        const least = Space.half;
        final across = (box.maxWidth + least) ~/ (Space.target + least);
        return Wrap(
          // A hair less than exact, so rounding does not wrap the last.
          spacing: across < 2
              ? least
              : (box.maxWidth - 0.1 - across * Space.target) / (across - 1),
          runSpacing: least,
          children: [
            for (final (key, name) in GoalWords.icons)
              IconChoiceButton(
                icon: glyphOf(key),
                label: GoalWords.icon(name),
                color: color,
                selected: key == chosen,
                onTap: () => onChosen(key),
              ),
          ],
        );
      },
    ),
  );
}

/// A goal's name in [color], its label over it: 48 dp to tap, the label
/// taken in.
class GoalNameField extends StatelessWidget {
  const GoalNameField({
    super.key,
    required this.controller,
    required this.color,
    required this.autofocus,
  });

  final TextEditingController controller;
  final Color color;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      TextField(
        controller: controller,
        autofocus: autofocus,
        style: TextStyle(
          fontSize: TextSize.large,
          fontWeight: FontWeight.w800,
          color: color,
        ),
        decoration: InputDecoration(
          isCollapsed: true,
          contentPadding: EdgeInsets.only(
            top: textGrowth(context) * TextSize.caption * FigureScale.wordsLine,
            bottom: Space.s1,
          ),
          border: InputBorder.none,
          constraints: const BoxConstraints(minHeight: Space.target),
          hintText: GoalWords.nameHint,
          hintMaxLines: hintLines(context),
          hintStyle: hintText.copyWith(fontSize: TextSize.heading),
        ),
      ),
      IgnorePointer(
        child: Text(
          GoalWords.name,
          style: TextStyle(
            fontSize: TextSize.caption,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    ],
  );
}
