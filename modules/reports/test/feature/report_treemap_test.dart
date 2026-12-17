import 'dart:io';
import 'dart:math';

import 'package:design/charts/treemap.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show groupDigits;
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/report_blocks.dart';
import 'package:ledger_reports/src/feature/report_book.dart';
import 'package:ledger_reports/src/feature/reports.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

final _today = DateTime.utc(2026, 9, 10);

/// A month of [count] categories, the largest spending [top] and each
/// next one about two thirds of the one before.
FakeReads _book(int count, int top, {bool hidden = false}) => FakeReads(
  [
    for (var i = 0; i < count; i++)
      spend(
        DateTime.utc(2026, 9, 1 + i % 9),
        max(1, (top * pow(0.66, i)).round()),
        '分類$i',
      ),
  ],
  today: _today,
  hidden: hidden,
);

/// The mosaic as [reportTreemap] chose it before R116-3, each amount
/// measured again for every layout tried: its height and its blocks'
/// rects, as drawn (4 in from each side).
(double, List<Rect>) _before(
  BuildContext context,
  BoxConstraints box,
  ReportBook book,
  Report report,
) {
  final names = report.names;
  final scale = textGrowth(context);
  final width = box.maxWidth;
  final minWidth = 84 * scale;
  final minHeight = 56 * scale;
  final base = width * 0.82;
  // The amount as written, or the dots while hidden if wider: a hidden
  // book's blocks make room for its figures too (review 146 MED-2).
  double amountWidth(int spent, {required bool large}) =>
      max(
        wordsWidth(
          context,
          groupDigits(spent),
          CategoryBlock.amountStyle(large: large),
        ),
        wordsWidth(
          context,
          book.money(spent),
          CategoryBlock.amountStyle(large: large),
        ),
      ) +
      2 * Space.s2;
  List<double> roomsOf(List<ReportShare> blocks, List<Rect> rects) => [
    for (final (i, r) in rects.indexed)
      min(
        (r.width - 8) /
            max(minWidth, amountWidth(blocks[i].amount, large: i == 0)),
        (r.height - 8) / minHeight,
      ),
  ];
  List<Rect> laid(List<ReportShare> blocks, double height) => treemapLayout([
    for (final b in blocks) b.amount,
  ], Rect.fromLTWH(0, 0, width, height));
  (double, List<Rect>) drawn(double height, List<Rect> rects) =>
      (height, [for (final r in rects) r.deflate(4)]);
  var height = base;
  var blocks = report.blocks(names.length);
  var rects = <Rect>[];
  for (var count = min(7, names.length); count >= 1; count--) {
    blocks = report.blocks(count);
    for (final stretch in const [1.0, 1.2, 1.4, 1.6]) {
      height = base * stretch;
      rects = laid(blocks, height);
      if (roomsOf(blocks, rects).every((room) => room >= 1)) {
        return drawn(height, rects);
      }
    }
  }
  height = base;
  for (var count = min(7, names.length); count >= 0; count--) {
    blocks = report.blocks(count);
    rects = laid(blocks, height);
    final rooms = roomsOf(blocks, rects);
    if (count == 0 ||
        [
          for (final (i, room) in rooms.indexed)
            if (blocks[i] is CategoryShare) room,
        ].every((room) => room >= 1)) {
      break;
    }
  }
  return drawn(height, rects);
}

/// The mosaic [reportTreemap] draws: its height and its blocks' rects.
(double, List<Rect>) _now(Widget mosaic) {
  final box = mosaic as SizedBox;
  final stack = box.child! as Stack;
  return (
    box.height!,
    [
      for (final child in stack.children)
        if (child case Positioned(
          :final left?,
          :final top?,
          :final width?,
          :final height?,
        ))
          Rect.fromLTWH(left, top, width, height),
    ],
  );
}

/// Builds [body] [width] wide with the text at [scale], then runs [check]
/// in that context.
Future<void> _within(
  WidgetTester tester,
  double width,
  double scale,
  void Function(BuildContext context, BoxConstraints box) check,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: LayoutBuilder(
                builder: (context, box) {
                  check(context, box);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  final period = ReportPeriod.of(ReportSpan.month, _today);

  // R116-3: each amount is measured once a build; the mosaic chosen is
  // the one chosen when it was measured for every layout tried.
  testWidgets('the mosaic is laid out as before for books, widths and text '
      'sizes of every kind', (tester) async {
    var cases = 0;
    for (final scale in const [1.0, 1.3, 1.5, 2.0]) {
      for (final width in const [296.0, 328.0, 380.0]) {
        for (final count in const [1, 2, 3, 5, 8, 12]) {
          for (final top in const [300, 48000, 9876543, 987654321]) {
            for (final hidden in const [false, true]) {
              final reads = _book(count, top, hidden: hidden);
              final book = bookOf(reads);
              final report = reportOf(reads, period, _today);
              await _within(tester, width, scale, (context, box) {
                final before = _before(context, box, book, report);
                final now = _now(
                  reportTreemap(context, box, book, report, onCategory: (_) {}),
                );
                final what =
                    '$count categories from $top, $width wide, text '
                    '$scale${hidden ? ', hidden' : ''}';
                expect(now.$1, before.$1, reason: what);
                expect(now.$2, before.$2, reason: what);
              });
              cases++;
            }
          }
        }
      }
    }
    expect(cases, 4 * 3 * 6 * 4 * 2);
  });

  // Review 146 MED-2: hidden, the blocks made room for the dots alone,
  // far narrower than a large book's nine digits: more and smaller blocks
  // than with the amounts shown, too small for the words in them. Now a
  // book's mosaic is the same whether its amounts are shown or hidden.
  testWidgets('a large book is laid out the same with its amounts hidden', (
    tester,
  ) async {
    for (final scale in const [1.0, 1.5, 2.0]) {
      for (final width in const [296.0, 328.0]) {
        for (final count in const [3, 5]) {
          final laid = [
            for (final hidden in const [false, true])
              (
                bookOf(_book(count, 987654321, hidden: hidden)),
                reportOf(_book(count, 987654321), period, _today),
              ),
          ];
          await _within(tester, width, scale, (context, box) {
            final [shown, hidden] = [
              for (final (book, report) in laid)
                _now(
                  reportTreemap(context, box, book, report, onCategory: (_) {}),
                ),
            ];
            final what = '$count categories, $width wide, text $scale';
            expect(hidden.$1, shown.$1, reason: what);
            expect(hidden.$2, shown.$2, reason: what);
          });
        }
      }
    }
  });

  // What a build of the mosaic takes, against the way before R116-3; slow
  // to be fair, so only when asked:
  // `BENCH=1 flutter test test/feature/report_treemap_test.dart`.
  testWidgets('bench: a build of the mosaic', (tester) async {
    for (final (what, top, scale) in const [
      ('small amounts, text 1.0', 4800, 1.0),
      ('nine digits, text 1.0', 987654321, 1.0),
      ('small amounts, text 2.0', 4800, 2.0),
      ('nine digits, text 2.0', 987654321, 2.0),
    ]) {
      final reads = _book(10, top);
      final book = bookOf(reads);
      final report = reportOf(reads, period, _today);
      int median(void Function() build) {
        for (var i = 0; i < 20; i++) {
          build();
        }
        final times = <int>[];
        for (var i = 0; i < 60; i++) {
          final watch = Stopwatch()..start();
          build();
          times.add(watch.elapsedMicroseconds);
        }
        return (times..sort())[times.length ~/ 2];
      }

      await _within(tester, 328, scale, (context, box) {
        final before = median(() => _before(context, box, book, report));
        final now = median(
          () => reportTreemap(context, box, book, report, onCategory: (_) {}),
        );
        // ignore: avoid_print
        print('treemap, $what: before $before µs, now $now µs');
      });
    }
  }, skip: Platform.environment['BENCH'] == null);
}
