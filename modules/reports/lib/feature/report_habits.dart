import 'dart:math';

import 'package:flutter/material.dart';

import 'donut.dart';

import 'package:design/display/amount.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';

import 'report_book.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../calc/report.dart';

import 'report_blocks.dart';
import '../model/words.dart';

// 習慣: where the money goes most, on which days, and under which tags.

/// 年度總結: the year in a few lines, atop 習慣 for a year.
List<Widget> yearSummarySection(ReportBook book, Report report) {
  final income = report.income;
  final kept = income - report.expense;
  final biggest = report.biggestSpend;
  final busiest = report.peak == null ? null : report.buckets[report.peak!];
  final merchant = report.merchants.isEmpty ? null : report.merchants.first;
  final lines = <(String, String)>[
    (
      ReportWords.kept,
      income <= 0
          ? book.moneySigned(kept)
          : ReportWords.keptOfIncome(
              book.moneySigned(kept),
              wholePercent(kept, income),
            ),
    ),
    (
      ReportWords.recorded,
      ReportWords.daysAndEntries(
        countOf(report.days, CountUnit.days),
        countOf(report.count, CountUnit.entries),
      ),
    ),
    if (busiest != null)
      (
        ReportWords.busiestMonth,
        ReportWords.monthSpent(busiest.label, book.money(busiest.expense)),
      ),
    if (biggest != null)
      (
        ReportWords.biggestSpend,
        '${formatMd(biggest.date)} ${biggest.title} '
            '${book.money(biggest.spending)}',
      ),
    if (merchant != null)
      (
        ReportWords.mostVisited,
        ReportWords.merchantVisits(
          merchant.$1,
          countOf(merchant.$2, CountUnit.times),
        ),
      ),
  ];
  return [
    const TitleRow(ReportWords.yearSummary),
    GroupBox(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s1,
      ),
      child: Column(
        children: [
          for (final (i, (label, value)) in lines.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: Space.s2),
              decoration: i == 0 ? null : ruleAbove,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 96, child: OneLine(label, style: mutedSmall)),
                  Expanded(
                    child: OneLine(
                      value,
                      alignment: AlignmentDirectional.centerEnd,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  ];
}

/// 習慣's two highlights: the day of the week spent most on, and the
/// merchant gone to most.
List<Widget> highlightsSection(ReportBook book, Report report) {
  final days = report.weekdays;
  final most = days.fold(0, max);
  final merchant = report.merchants.isEmpty ? null : report.merchants.first;
  if (most <= 0 && merchant == null) return const [];
  return [
    CardGrid(gap: 10, [
      ReportBlock(
        glyph: Glyph.calendar,
        color: AppColors.negative,
        label: ReportWords.busiestDay,
        value: most <= 0
            ? '—'
            : ReportWords.weekday(weekdayNames[days.indexOf(most)]),
        sub: most <= 0 ? '' : ReportWords.stretchTotal(book.money(most)),
      ),
      ReportBlock(
        glyph: Glyph.store,
        color: AppColors.positive,
        label: ReportWords.mostVisited,
        value: merchant?.$1 ?? '—',
        sub: merchant == null
            ? ''
            : ReportWords.visits(
                countOf(merchant.$2, CountUnit.times),
                book.money(divideRounded(merchant.$3, merchant.$2)),
              ),
      ),
    ]),
  ];
}

/// 常去商家: the merchants gone to most, as a donut beside a list of how
/// often each was gone to and how much each time.
List<Widget> merchantsSection(ReportBook book, Report report) {
  final rows = report.merchants.take(4).toList();
  if (rows.isEmpty) return const [];
  final total = rows.fold(0, (sum, r) => sum + r.$3);
  return [
    TitleRow(
      ReportWords.merchants,
      trailing: Text(
        ReportWords.merchantsTotal(rows.length, book.money(total)),
        style: mutedSmall,
      ),
    ),
    Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s4,
      ),
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
      ),
      child: Builder(
        builder: (context) {
          // With large text the donut above the list, and each total
          // under its merchant's words: beside them, on a small phone,
          // they leave 每次約 2,793 no room (review 128).
          final whole = largeText(context);
          final donut = Donut(
            size: 96,
            thickness: 20,
            slices: [
              for (final (i, r) in rows.indexed)
                (r.$3, AppColors.shades[(i + 2) % AppColors.shades.length]),
            ],
          );
          final list = Column(
            children: [
              for (final (i, (name, count, amount)) in rows.indexed)
                _merchantRow(book, i, name, count, amount, whole: whole),
            ],
          );
          if (whole) {
            return Column(
              children: [
                donut,
                const SizedBox(height: Space.s4),
                list,
              ],
            );
          }
          return Row(
            children: [
              donut,
              const SizedBox(width: Space.s4),
              Expanded(child: list),
            ],
          );
        },
      ),
    ),
  ];
}

/// The [i]th merchant of 常去商家: its colour beside the donut's, its
/// name, how often it was gone to and how much each time, and its total:
/// beside them, or under them when [whole].
Widget _merchantRow(
  ReportBook book,
  int i,
  String name,
  int count,
  int amount, {
  required bool whole,
}) {
  final total = Text(
    book.money(amount),
    style: const TextStyle(fontWeight: FontWeight.w800),
  );
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.s1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Space.s1),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: AppColors.shades[(i + 2) % AppColors.shades.length],
              borderRadius: BorderRadius.circular(Radii.extraSmall),
            ),
          ),
        ),
        const SizedBox(width: Space.s2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WholeText(
                name,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              KeepFigures(
                child: Text(
                  ReportWords.visits(
                    countOf(count, CountUnit.times),
                    book.money(divideRounded(amount, count)),
                  ),
                  style: mutedCaption,
                ),
              ),
              if (whole) total,
            ],
          ),
        ),
        if (!whole) total,
      ],
    ),
  );
}

/// 星期: what was spent on each day of the week over the period, the
/// heaviest day in the spending colour.
List<Widget> weekdaysSection(Report report) {
  final days = report.weekdays;
  final most = days.fold(0, max);
  if (most <= 0) return const [];
  final heaviest = days.indexOf(most);
  return [
    TitleRow(
      ReportWords.weekdays,
      trailing: const Text(ReportWords.dailyAverageLine, style: mutedSmall),
    ),
    GroupBox(
      padding: const EdgeInsets.fromLTRB(
        Space.s2,
        Space.s4,
        Space.s2,
        Space.s2,
      ),
      child: Column(
        children: [
          SizedBox(
            height: 96,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (i, spent) in days.indexed)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.s2,
                            ),
                            child: FractionallySizedBox(
                              heightFactor: spent <= 0
                                  ? 0.03
                                  : max(spent / most, 0.06),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: i == heaviest
                                      ? markOf(AppColors.negative)
                                      : softOf(markOf(AppColors.negative)),
                                  borderRadius: BorderRadius.circular(
                                    Radii.small,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  // Inside the box, refunds outweighing a day's spending
                  // or not (review 92, R92-8).
                  bottom:
                      96 *
                      (days.fold(0, (s, d) => s + d) / 7 / most).clamp(0, 1),
                  child: CustomPaint(
                    size: const Size(double.infinity, 1),
                    painter: DashesPainter(AppColors.muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.s2),
          Row(
            children: [
              for (final (i, name) in weekdayNames.indexed)
                Expanded(child: _weekdayName(name, peak: i == heaviest)),
            ],
          ),
        ],
      ),
    ),
  ];
}

/// A weekday's name under its bar, red and bold on the heaviest day.
Widget _weekdayName(String name, {required bool peak}) => Text(
  name,
  textAlign: TextAlign.center,
  style: TextStyle(
    fontSize: TextSize.caption,
    fontWeight: peak ? FontWeight.w700 : FontWeight.w500,
    color: peak ? AppColors.negative : AppColors.muted,
  ),
);

List<Widget> tagsSection(ReportBook book, Report report) {
  final rows = report.tags;
  if (rows.isEmpty) return const [];
  final counts = {for (final (tag, n, _) in book.reads.tagStats) tag: n};
  return [
    const TitleRow(Words.tag),
    CardGrid(columns: 3, gap: 8, [
      for (final (tag, amount) in rows.take(9))
        ColorCard(
          color: nameColor(tag),
          radius: Radii.large,
          padding: const EdgeInsets.fromLTRB(
            Space.s3,
            Space.s2,
            Space.s2,
            Space.s2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WholeText(
                '#$tag',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: deepOf(nameColor(tag)),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  book.money(amount),
                  style: const TextStyle(
                    fontSize: TextSize.heading,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (counts[tag] case final n?)
                Text(countOf(n, CountUnit.entries), style: mutedCaption),
            ],
          ),
        ),
    ]),
  ];
}
