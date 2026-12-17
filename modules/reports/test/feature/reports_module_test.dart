import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_reports/src/feature/reports.dart';
import 'package:ledger_reports/src/feature/reports_module.dart';
import 'package:shell/points.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  final today = DateTime.utc(2026, 10, 31);
  final reads = FakeReads([
    earn(DateTime.utc(2026, 10, 1), 40000),
    spend(DateTime.utc(2026, 10, 2), 10000, '飲食'),
  ], today: today);
  final contributions = Contributions();
  ReportsModule.install(
    contributions,
    const ModuleHost(),
    reads: (book) => reads,
    looks: looks,
  );

  test('the module adds 財務報表 and its button in 報表與投資', () {
    final page = contributions.of(ShellPoints.pages).single;
    expect(page.key, ReportsPages.reports);
    expect(page.parent, isNull);
    final more = contributions.of(ShellPoints.moreEntries).single;
    expect(more.group, MoreGroup.reports);
    expect(more.order, MoreOrder.reports);
  });

  testWidgets('the button says this month\'s savings rate and opens the '
      'page, which draws the report', (tester) async {
    final opened = <PageKey>[];
    final nav = FakeNav();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ListView(
              children: [
                contributions
                    .of(ShellPoints.moreEntries)
                    .single
                    .build(
                      context,
                      MoreContext(book: FakeView(reads), open: opened.add),
                    ),
                SizedBox(
                  height: 1200,
                  child: contributions
                      .of(ShellPoints.pages)
                      .single
                      .build(
                        context,
                        PageContext(
                          book: FakeView(reads),
                          edits: FakeEdits(),
                          nav: nav,
                        ),
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 30,000 of 40,000 kept.
    expect(find.text('結餘率 75%'), findsOneWidget);
    expect(find.byType(ReportsPage), findsOneWidget);
    await tester.tap(find.text('財務報表').first);
    expect(opened, [ReportsPages.reports]);
  });

  testWidgets('with no income this month the button names no rate '
      '(UX-04)', (tester) async {
    final quiet = FakeReads([
      spend(DateTime.utc(2026, 10, 2), 300, '飲食'),
    ], today: today);
    final none = Contributions();
    ReportsModule.install(
      none,
      const ModuleHost(),
      reads: (book) => quiet,
      looks: looks,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => none
                .of(ShellPoints.moreEntries)
                .single
                .build(
                  context,
                  MoreContext(book: FakeView(quiet), open: (_) {}),
                ),
          ),
        ),
      ),
    );
    expect(find.text('結餘率 —'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });
}
