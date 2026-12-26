import 'dart:math';

import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../calc/report.dart';
import '../model/words.dart';
import 'category_bubbles.dart';
import 'report_book.dart';

/// Under the bubbles: the category that spent the most more than a year
/// before, then each category's own bars, stretch by stretch, with how it
/// compares. A tap on a row opens [onCategory].
class CategoryTrends extends StatelessWidget {
  const CategoryTrends({
    super.key,
    required this.book,
    required this.report,
    required this.byMonth,
    required this.onCategory,
  });

  final ReportBook book;
  final Report report;

  /// The bars are months; otherwise weeks of a month.
  final bool byMonth;
  final ValueChanged<String> onCategory;

  @override
  Widget build(BuildContext context) {
    final most = report.mostMore;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (most != null) _MostMore(book: book, name: most.$1, more: most.$2),
        SectionTitle(
          byMonth ? ReportWords.byMonth : ReportWords.byWeek,
          trailing: const Text(ReportWords.arrowsMean, style: mutedSmall),
        ),
        for (final name in report.names)
          _TrendRow(
            book: book,
            report: report,
            name: name,
            onTap: () => onCategory(name),
          ),
      ],
    );
  }
}

/// 比去年多最多: which category, and by how much.
class _MostMore extends StatelessWidget {
  const _MostMore({required this.book, required this.name, required this.more});

  final ReportBook book;
  final String name;
  final int more;

  @override
  Widget build(BuildContext context) {
    final category = book.reads.category(name);
    final color = shownColor(Color(category.color));
    final by = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        '▲ ${book.money(more)}',
        maxLines: 1,
        style: TextStyle(
          fontSize: TextSize.title,
          fontWeight: FontWeight.w800,
          color: AppColors.ofSpendingChange(1),
        ),
      ),
    );
    // Under the name with large words, which leave no room beside it.
    final under = largeText(context);
    return Container(
      margin: const EdgeInsets.only(top: Space.s3),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s3,
        vertical: Space.s2,
      ),
      decoration: BoxDecoration(
        color: tintOf(color),
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Row(
        children: [
          SquareIcon(book.glyphOf(category), color, size: IconTile.row),
          const SizedBox(width: Space.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(ReportWords.mostMore, style: mutedCaption),
                OneLine(
                  name,
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (under) by,
              ],
            ),
          ),
          if (!under) ...[const SizedBox(width: Space.s2), Flexible(child: by)],
        ],
      ),
    );
  }
}

class _TrendRow extends StatelessWidget {
  const _TrendRow({
    required this.book,
    required this.report,
    required this.name,
    required this.onTap,
  });

  final ReportBook book;
  final Report report;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final category = book.reads.category(name);
    final color = shownColor(Color(category.color));
    final amount = report.spending[name]!;
    final change = CategoryBubbles.changeOn(amount, report.lastSpending[name]);
    // With large words the bars go under them, as wide as the row.
    final whole = largeText(context);
    final bars = SizedBox(
      height: 26,
      child: CustomPaint(
        painter: TrendBars(
          report.spentBy(name),
          now: report.runningStretch,
          color: markOf(color),
          past: pastMarkOf(color),
          ahead: AppColors.track,
        ),
      ),
    );
    return ReadAsButton(
      label: name,
      value: [
        book.spoken(amount, sense: AmountSense.spending),
        if (change != null) ReportWords.changeOnLastYear(change),
      ].join('，'),
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.small),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  GlyphIcon(
                    book.glyphOf(category),
                    size: 20,
                    color: deepOf(color),
                  ),
                  const SizedBox(width: Space.s2),
                  Expanded(
                    flex: 4,
                    child: OneLine(
                      name,
                      style: const TextStyle(
                        fontSize: TextSize.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.s2),
                  if (!whole) ...[
                    Expanded(flex: 5, child: bars),
                    const SizedBox(width: Space.s2),
                  ],
                  Expanded(
                    flex: whole ? 5 : 4,
                    child: _figures(amount, change),
                  ),
                ],
              ),
              if (whole) ...[
                const SizedBox(height: Space.s1),
                bars,
                const SizedBox(height: Space.s2),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// What it spent, over how that compares with a year before.
  Widget _figures(int amount, int? change) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OneLine(
        book.money(amount),
        alignment: AlignmentDirectional.centerEnd,
        style: const TextStyle(
          fontSize: TextSize.body,
          fontWeight: FontWeight.w800,
        ),
      ),
      if (change != null)
        OneLine(
          ReportWords.changeShort(change),
          alignment: AlignmentDirectional.centerEnd,
          style: TextStyle(
            fontSize: TextSize.caption,
            fontWeight: FontWeight.w800,
            color: AppColors.ofSpendingChange(change),
          ),
        ),
    ],
  );
}

/// A category's small bars, one a stretch, as high as the highest of its
/// own: the one under way ([now]) in [color], the others in [past], and a
/// short stub in [ahead] for one with nothing spent or still to come.
class TrendBars extends CustomPainter {
  const TrendBars(
    this.amounts, {
    required this.now,
    required this.color,
    required this.past,
    required this.ahead,
  });

  final List<int> amounts;
  final int? now;
  final Color color;
  final Color past;
  final Color ahead;

  @override
  void paint(Canvas canvas, Size size) {
    if (amounts.isEmpty) return;
    final most = amounts.fold(0, max);
    final each = size.width / amounts.length;
    // A few bars keep to one width rather than fill the row as blocks.
    final width = min(each * 0.78, 12.0);
    for (final (i, amount) in amounts.indexed) {
      final empty = amount <= 0;
      final height = empty ? 3.0 : max(5.0, size.height * amount / most);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            each * i + (each - width) / 2,
            size.height - height,
            width,
            height,
          ),
          Radius.circular(min(width / 2, 2.5)),
        ),
        Paint()
          ..color = empty
              ? ahead
              : i == now
              ? color
              : past,
      );
    }
  }

  @override
  bool shouldRepaint(TrendBars old) =>
      old.now != now ||
      old.color != color ||
      old.past != past ||
      old.ahead != ahead ||
      !_same(old.amounts, amounts);

  static bool _same(List<int> a, List<int> b) =>
      identical(a, b) ||
      a.length == b.length && a.indexed.every((at) => at.$2 == b[at.$1]);
}
