import 'package:flutter/material.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/spacing.dart';

import '../model/report_reads.dart';
import 'report_book.dart';

import 'package:ledger_entries/model.dart' show Entry;
import 'package:shell/book.dart';

import '../calc/report.dart';
import '../calc/report_period.dart';

import '../model/words.dart';
import 'reports_page_state.dart';

import 'dart:math';

import 'package:design/charts/treemap.dart';

import 'package:design/display/amount.dart';

import 'report_blocks.dart';

/// 財務報表: any stretch of time, not only a month. A month, quarter, year
/// or chosen range: what was left, how income and spending went stretch
/// by stretch, net worth, what the spending was made of against the same
/// time a year before, where it went and under which tags.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.book, required this.nav});

  final ReportBook book;
  final ShellNav nav;

  @override
  State<ReportsPage> createState() => ReportsPageState();
}

/// How the block that gathers the smallest categories looks: named 其他,
/// but a block of its own ([RestShare]), whatever the categories are
/// called.
ReportCategory _restBlock() =>
    ReportCategory(ReportWords.rest, 'other', AppColors.faint.toARGB32());

/// The report of [period] from the parts of [book] it reads.
Report reportOf(ReportReads book, ReportPeriod period) =>
    Report.of(period, source: book, today: book.today);

/// The period's 預定 entries, apart from its sums: how many and what they
/// will spend once their days come (D25); null when it has none.
Widget? reportPlannedRow(ReportBook book, Report report) =>
    report.planned.isEmpty
    ? null
    : TitleRow(
        ReportWords.planned(
          report.planned.length,
          book.money(report.plannedSpending),
        ),
      );

/// The entries of [period] spent under [name] by today, and how much of
/// them was ([Report.spentUnder]).
(List<Entry>, int) reportSpentUnder(
  ReportBook book,
  String name,
  ReportPeriod period,
) => Report.spentUnder(name, book, period, book.today);

/// The categories of [report] as blocks sized by what they spent, [box]
/// wide. As many of the largest as get a block big enough to read, the
/// rest together: on a small phone or with large text, fewer blocks. A
/// category's block opens [onCategory].
Widget reportTreemap(
  BuildContext context,
  BoxConstraints box,
  ReportBook book,
  Report report, {
  required ValueChanged<String> onCategory,
}) {
  final names = report.names;
  // The shares are of what the blocks spent, refunds below nothing
  // left aside (review 48 #1).
  final expense = report.spentOnBlocks;
  final scale = textGrowth(context);
  final width = box.maxWidth;
  // What a block needs: its name with the share over its amount.
  final minWidth = 84 * scale;
  final minHeight = 56 * scale;
  final base = width * 0.82;
  // And its amount whole on a line, which a large book's nine digits
  // need more room for than the name does (R111-4). [spent] is a total
  // in the home currency, as the block shows it.
  double amountWidth(int spent, {required bool large}) =>
      wordsWidth(
        context,
        book.money(spent),
        CategoryBlock.amountStyle(large: large),
      ) +
      2 * Space.s2;
  // How well [rects] hold [blocks]: 1 or more when every block has the
  // room it needs, else the share of it the tightest one has.
  double roomOf(List<ReportShare> blocks, List<Rect> rects) => [
    for (final (i, r) in rects.indexed)
      min(
        (r.width - 8) /
            max(minWidth, amountWidth(blocks[i].amount, large: i == 0)),
        (r.height - 8) / minHeight,
      ),
  ].fold(double.infinity, min);
  var height = base;
  var blocks = report.blocks(names.length);
  var rects = <Rect>[];
  var fits = false;
  ({double room, List<ReportShare> blocks, List<Rect> rects, double height})?
  nearest;
  // Taller first, then fewer blocks: a category merged into 其他
  // only when no height up to half again more makes room for it.
  search:
  for (var count = min(7, names.length); count >= 1; count--) {
    blocks = report.blocks(count);
    for (final stretch in const [1.0, 1.2, 1.4, 1.6]) {
      height = base * stretch;
      rects = treemapLayout([
        for (final b in blocks) b.amount,
      ], Rect.fromLTWH(0, 0, width, height));
      final room = roomOf(blocks, rects);
      if (room >= 1) {
        fits = true;
        break search;
      }
      if (room > (nearest?.room ?? 0)) {
        nearest = (room: room, blocks: blocks, rects: rects, height: height);
      }
    }
  }
  // When none has room: the layout that comes nearest, while its
  // tightest block is still read at three quarters of its size, as a
  // large book's amounts need; else the fewest blocks, as ever.
  if (!fits && nearest != null && nearest.room >= 0.75) {
    (blocks, rects, height) = (nearest.blocks, nearest.rects, nearest.height);
  }
  return SizedBox(
    height: height,
    child: Stack(
      children: [
        for (final (i, block) in blocks.indexed)
          if (i < rects.length)
            Positioned.fromRect(
              rect: rects[i].deflate(4),
              child: switch (block) {
                CategoryShare(:final name, :final amount, :final last) =>
                  CategoryBlock(
                    book: book,
                    category: book.category(name),
                    amount: amount,
                    share: percent(amount, expense),
                    change: last == null || last == 0
                        ? null
                        : percent(amount - last, last),
                    large: i == 0,
                    onTap: () => onCategory(name),
                  ),
                // The smallest together: a block of its own, never
                // taken for a category called 其他 (D53).
                RestShare(:final amount) => CategoryBlock(
                  book: book,
                  category: _restBlock(),
                  amount: amount,
                  share: percent(amount, expense),
                  change: null,
                  large: i == 0,
                  onTap: null,
                ),
              },
            ),
      ],
    ),
  );
}
