import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../../../core/messages/tags_messages.dart';
import '../model/tag_summary.dart';
import 'tag_summary_blocks.dart' show spokenTotal;

/// Tags as squares in the tint of each one's colour, two to a row: the
/// name, what it came to, and at the foot its months and how many
/// entries. One to a row when a figure would not fit half the page.
class TagTiles extends StatelessWidget {
  const TagTiles(
    this.tags, {
    super.key,
    required this.shown,
    required this.year,
    required this.onOpen,
  });

  final List<TagSummary> tags;

  /// The amounts as the book shows them, dots while they are hidden.
  final Shown shown;

  /// The year the page is on: the months of a tag of another say theirs.
  final int year;
  final ValueChanged<String> onOpen;

  static const _figure = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
    height: 1.15,
  );

  static const _padding = Space.s3;

  /// What [tag] spent; what it brought in when it only did that.
  String _amount(TagSummary tag) =>
      tag.earnedOnly ? shown.moneySigned(tag.income) : shown.money(tag.spent);

  @override
  Widget build(BuildContext context) => CardGrid(
    [for (final tag in tags) _tile(tag)],
    gap: Space.s2,
    fit: FigureFit(
      [for (final tag in tags) _amount(tag)],
      _figure,
      across: _padding * 2,
    ),
  );

  Widget _tile(TagSummary tag) {
    final color = nameColor(tag.tag);
    final ink = deepOf(color);
    final name = TagsWords.tag(tag.tag);
    final months = TagsWords.months(tag.from, tag.to, year: year);
    final entries = countOf(tag.entries.length, CountUnit.entries);
    final nameStyle = TextStyle(
      fontSize: TextSize.body,
      fontWeight: FontWeight.w700,
      color: ink,
    );
    return ColorCard(
      color: color,
      radius: Radii.largeIncreased,
      padding: const EdgeInsets.all(_padding),
      label: name,
      spoken: [
        tag.earnedOnly
            ? shown.spoken(tag.income, sense: AmountSense.income)
            : spokenTotal(tag, shown),
        months,
        entries,
      ].join('，'),
      onTap: () => onOpen(tag.tag),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // Taller beside a longer name: the figure keeps to the foot.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // On one line, a little smaller where it just does not fit; a
          // long name on two rather than cut, as an account's.
          name.characters.length <= 9
              ? OneLine(name, style: nameStyle)
              : WholeText(name, lines: 2, style: nameStyle),
          Padding(
            padding: const EdgeInsets.only(top: Space.s1),
            // How many entries beside the figure, or under it when both do
            // not fit on a line.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: Space.s2,
              children: [
                OneLine(
                  _amount(tag),
                  style: tag.earnedOnly
                      ? _figure.copyWith(color: AppColors.positive)
                      : _figure,
                ),
                OneLine(
                  entries,
                  style: TextStyle(fontSize: TextSize.caption, color: ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
