import 'package:flutter/material.dart';

import 'package:design/charts/bubble_chart.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';

import '../calc/report.dart';
import '../model/report_reads.dart';
import '../model/words.dart';
import 'report_book.dart';

/// The categories of [report] as bubbles, as large as what each spent
/// ([BubbleChart]): the largest ones, and the rest together in one of their
/// own, never taken for a category called 其他 (D53). A tap on a category's
/// opens [onCategory].
class CategoryBubbles extends StatelessWidget {
  const CategoryBubbles({
    super.key,
    required this.book,
    required this.report,
    required this.onCategory,
  });

  final ReportBook book;
  final Report report;
  final ValueChanged<String> onCategory;

  /// How many bubbles there are at most, the rest's among them.
  static const _most = 8;

  @override
  Widget build(BuildContext context) {
    final names = report.names;
    // The shares are of what the bubbles spent, refunds below nothing
    // left aside (review 48 #1).
    final whole = report.spentOnBlocks;
    return BubbleChart(
      bubbles: [
        for (final share in report.blocks(
          names.length > _most ? _most - 1 : _most,
        ))
          switch (share) {
            CategoryShare(:final name, :final amount, :final last) => _bubble(
              name,
              book.reads.category(name),
              amount,
              percent(amount, whole),
              change: changeOn(amount, last),
              onTap: () => onCategory(name),
            ),
            RestShare(:final amount) => _bubble(
              RestShare,
              ReportCategory(
                ReportWords.rest,
                'other',
                AppColors.faint.toARGB32(),
              ),
              amount,
              percent(amount, whole),
            ),
          },
      ],
    );
  }

  Bubble _bubble(
    Object id,
    ReportCategory category,
    int amount,
    int share, {
    int? change,
    VoidCallback? onTap,
  }) => Bubble(
    id: id,
    amount: amount,
    label: '${category.name} $share%',
    spoken: [
      book.spoken(amount, sense: AmountSense.spending),
      if (change != null) ReportWords.changeOnLastYear(change),
    ].join('，'),
    onTap: onTap,
    build: (radius) => CategoryBubble(
      glyph: book.glyphOf(category),
      category: category,
      amount: book.money(amount),
      share: share,
      radius: radius,
    ),
  );

  /// By how many percent [amount] is over or under [last], a year before;
  /// null with nothing spent then.
  static int? changeOn(int amount, int? last) =>
      last == null || last == 0 ? null : percent(amount - last, last);
}

/// One bubble: the category's mark over its share; its name as well where
/// there is room, and what it spent on the largest.
class CategoryBubble extends StatelessWidget {
  const CategoryBubble({
    super.key,
    required this.glyph,
    required this.category,
    required this.amount,
    required this.share,
    required this.radius,
  });

  final Glyph glyph;
  final ReportCategory category;
  final String amount;
  final int share;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final color = shownColor(Color(category.color));
    final ink = deepOf(color);
    // A long name in a small bubble would be too small to read: its mark and
    // its share stand for it, and the row under them says it.
    final named = radius > 36 && category.name.length * 8 < radius * 1.6;
    final large = radius > 58 && named;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        // Lit from above at the left, as a ball is; where its words are, no
        // stronger than they read on ([deepOf]).
        gradient: RadialGradient(
          center: const Alignment(-0.4, -0.5),
          radius: 0.95,
          colors: [
            tintOf(color, 0.18),
            tintOf(color, 0.3),
            tintOf(color, 0.46),
          ],
          stops: const [0, 0.65, 1],
        ),
      ),
      child: Center(
        child: SizedBox(
          // What a circle leaves for words a little over and under its
          // middle.
          width: radius * 1.6,
          height: radius * 1.5,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GlyphIcon(
                  glyph,
                  size: large
                      ? 30
                      : named
                      ? 22
                      : 17,
                  color: ink,
                ),
                if (named)
                  Text(
                    category.name,
                    style: TextStyle(
                      fontSize: large ? TextSize.body : TextSize.caption,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                Text(
                  '$share%',
                  style: TextStyle(
                    fontSize: large
                        ? TextSize.figure
                        : named
                        ? TextSize.title
                        : TextSize.small,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                if (large)
                  Text(
                    amount,
                    style: const TextStyle(
                      fontSize: TextSize.small,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
