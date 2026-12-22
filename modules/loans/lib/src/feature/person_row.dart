import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';

/// The first letter of a name, for its circle.
String _initial(String name) {
  final runes = name.trim().runes;
  return runes.isEmpty ? '?' : String.fromCharCode(runes.first);
}

/// The first letter of a name in a solid circle of its colour.
class PersonInitial extends StatelessWidget {
  const PersonInitial(this.name, {super.key, this.size = IconTile.row});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: solidFill(nameColor(name)),
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: Text(
      _initial(name),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: size * 0.42,
        fontWeight: FontWeight.w800,
        color: solidInk(nameColor(name)),
      ),
    ),
  );
}

/// A person paid for, on the tint of their name's colour: their initial,
/// their name over what is said of them ([lines]: 欠你 1,200 and 最久 3
/// 天), and what can be done from the list at the end: 收回 while there is
/// something to collect, 恢復 for one put away.
class PersonRow extends StatelessWidget {
  const PersonRow({
    super.key,
    required this.name,
    required this.lines,
    required this.spoken,
    this.onTap,
    this.action,
  });

  final String name;

  /// What is said under the name: on one line when it fits, else a line
  /// each.
  final List<String> lines;

  /// [lines] as a screen reader says them, amounts in words.
  final List<String> spoken;
  final VoidCallback? onTap;

  /// The pill at the end: its word, what a screen reader says of it, with
  /// the name, and what it does.
  final ({String word, String spoken, VoidCallback onTap})? action;

  @override
  Widget build(BuildContext context) {
    final color = nameColor(name);
    final ink = deepOf(color);
    final action = this.action;
    // The card's label says it all, from the name on, not from the
    // initial on the round mark; the pill is read and pressed apart.
    final words = ExcludeSemantics(
      child: Row(
        children: [
          PersonInitial(name),
          const SizedBox(width: Space.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WholeText(
                  name,
                  style: TextStyle(
                    fontSize: TextSize.title,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                _Said(lines, color: ink),
              ],
            ),
          ),
        ],
      ),
    );
    final button = action == null
        ? null
        : _Pill(action.word, label: action.spoken, onTap: action.onTap);
    return ColorCard(
      color: color,
      radius: Radii.large,
      onTap: onTap,
      label: LoansWords.said(name, spoken),
      controlsInside: true,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s3,
        vertical: Space.s2,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Space.target),
        child: button == null
            ? words
            // With large text the button goes under the words, which then
            // have the whole width.
            : largeText(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  words,
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: button,
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: words),
                  const SizedBox(width: Space.s2),
                  button,
                ],
              ),
      ),
    );
  }
}

/// [lines] joined on one line, or a line each when that is too long.
class _Said extends StatelessWidget {
  const _Said(this.lines, {required this.color});

  final List<String> lines;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: TextSize.small,
      fontWeight: FontWeight.w600,
      color: color,
    );
    final one = LoansWords.together(lines);
    return LayoutBuilder(
      builder: (context, box) {
        final fits =
            wordsWidth(context, one, style) * FigureScale.card <= box.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in fits ? [one] : lines)
              OneLine(line, style: style),
          ],
        );
      },
    );
  }
}

/// A word at the end of a person's row: a pill, pressed anywhere in 48 dp.
class _Pill extends StatelessWidget {
  const _Pill(this.word, {required this.label, required this.onTap});

  final String word;

  /// What a screen reader says: whose row it is, too.
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TapArea(
    label: label,
    onTap: onTap,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: PressColors.raised,
        borderRadius: BorderRadius.circular(Radii.full),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s2,
        ),
        child: Text(
          word,
          style: TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
            color: pressInk(AppColors.accent),
          ),
        ),
      ),
    ),
  );
}
