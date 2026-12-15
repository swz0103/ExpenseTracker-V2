import 'package:flutter/material.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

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
import 'package:design/display/shown.dart';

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

/// The report of [period] as of [today] from the parts of [source] it
/// reads.
Report reportOf(ReportSource source, ReportPeriod period, DateTime today) =>
    Report.of(period, source: source, today: today);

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
) => Report.spentUnder(name, book.reads, period, book.view.today);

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
  final scale = textGrowth(context);
  final width = box.maxWidth;
  // What a block needs: its name with the share over its amount.
  final minWidth = 84 * scale;
  final minHeight = 56 * scale;
  final base = width * 0.82;
  // And its amount whole on a line ([_AmountRoom]).
  final amountWidth = _AmountRoom(context, book).of;

  // Whether each of [rects] holds its block of [blocks] with the room it
  // needs, of those [counted] (all unless given). Its height is asked
  // first and the blocks one by one, so an amount is measured only for a
  // block tall enough, and only until one falls short.
  bool roomy(
    List<ReportShare> blocks,
    List<Rect> rects, {
    bool Function(ReportShare block) counted = _every,
  }) => rects.indexed.every(
    (at) =>
        !counted(blocks[at.$1]) ||
        (at.$2.height - 8) / minHeight >= 1 &&
            (at.$2.width - 8) /
                    max(
                      minWidth,
                      amountWidth(blocks[at.$1].amount, large: at.$1 == 0),
                    ) >=
                1,
  );
  List<Rect> laid(List<ReportShare> blocks, double height) => treemapLayout([
    for (final b in blocks) b.amount,
  ], Rect.fromLTWH(0, 0, width, height));
  var height = base;
  var blocks = report.blocks(names.length);
  var rects = <Rect>[];
  // Taller first, then fewer blocks: a category merged into 其他
  // only when no height up to half again more makes room for it.
  for (var count = min(7, names.length); count >= 1; count--) {
    blocks = report.blocks(count);
    for (final stretch in const [1.0, 1.2, 1.4, 1.6]) {
      height = base * stretch;
      rects = laid(blocks, height);
      if (roomy(blocks, rects)) {
        return _treemap(
          context,
          book,
          report,
          blocks,
          rects,
          height,
          onCategory: onCategory,
        );
      }
    }
  }
  // When none has room, as with a large book's amounts at large text:
  // more categories folded into 其他 at the plain height rather than
  // taller blocks (D160), down to every one, until each category's block
  // has room; a 其他 too small to fill is drawn as it comes, as ever.
  height = base;
  for (var count = min(7, names.length); count >= 0; count--) {
    blocks = report.blocks(count);
    rects = laid(blocks, height);
    if (count == 0 ||
        roomy(blocks, rects, counted: (block) => block is CategoryShare)) {
      break;
    }
  }
  return _treemap(
    context,
    book,
    report,
    blocks,
    rects,
    height,
    onCategory: onCategory,
  );
}

bool _every(ReportShare block) => true;

/// What a block of the mosaic needs across for its amount whole on a
/// line, which a large book's nine digits need more room for than the
/// name does (R111-4); the amount is a total in the home currency, as
/// the block shows it. Each amount is measured once a build, whatever
/// the layouts tried (R116-3): a text layout for each block of each try
/// took 1–1.6 ms a build against 30–40 µs. The text scale is the build's
/// own, so the words and their size are the key. While amounts are
/// hidden a block still makes room for its amount as written, not only
/// for the narrower dots: the mosaic is laid out as with the amounts
/// shown, so hiding them neither crams the blocks (review 146 MED-2) nor
/// tells their sizes by a layout of its own.
final class _AmountRoom {
  _AmountRoom(this.context, this.book);

  final BuildContext context;
  final ReportBook book;
  final _widths = <(String, bool), double>{};

  /// The room for [spent] on a block, the [large] one or another.
  double of(int spent, {required bool large}) {
    final style = CategoryBlock.amountStyle(large: large);
    double measured(String words) =>
        _widths[(words, large)] ??= wordsWidth(context, words, style);
    return max(
          measured(const Shown(false).money(spent)),
          measured(book.money(spent)),
        ) +
        CategoryBlock.padding.horizontal;
  }
}

/// [blocks] drawn in [rects], [height] high.
Widget _treemap(
  BuildContext context,
  ReportBook book,
  Report report,
  List<ReportShare> blocks,
  List<Rect> rects,
  double height, {
  required ValueChanged<String> onCategory,
}) {
  // The shares are of what the blocks spent, refunds below nothing
  // left aside (review 48 #1).
  final expense = report.spentOnBlocks;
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
                    category: book.reads.category(name),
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
