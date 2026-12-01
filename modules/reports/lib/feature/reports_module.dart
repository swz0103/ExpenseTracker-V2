import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show wholePercent;
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/report_reads.dart';
import '../model/words.dart';
import 'report_book.dart';
import 'reports.dart';

/// The reports module's pages.
abstract final class ReportsPages {
  /// 財務報表.
  static const reports = PageKey('reports.reports');
}

/// The reports module as the app's composition root takes it in: what it
/// adds to the contribution points, and nothing else. The app reaches
/// the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class ReportsModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('reports');

  /// Where 財務報表 stands among 報表與投資's buttons on 更多: first,
  /// before the app's own (10, 20…).
  static const moreOrder = 5;

  /// Adds the module's contributions to [contributions]: 財務報表's page
  /// and its button on 更多. [reads] reads the report's book from the
  /// one a page is given, and [looks] is what the app draws for it;
  /// [host] is what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required ReportReads Function(BookView book) reads,
    required ReportsLooks looks,
  }) {
    contributions
        .on(ShellPoints.pages)
        .add(
          owner,
          ShellPage(
            key: ReportsPages.reports,
            build: (context, page) => ReportsPage(
              book: ReportBook(reads(page.book), page.book, looks),
              nav: page.nav,
            ),
          ),
        );
    contributions
        .on(ShellPoints.moreEntries)
        .add(
          owner,
          MoreEntry(
            key: 'reports',
            group: MoreGroup.reports,
            order: moreOrder,
            build: (context, more) {
              final book = reads(more.book);
              final today = book.today;
              final (income, expense) = book.monthTotals(
                today.year,
                today.month,
              );
              return ToolButton(
                glyph: Glyph.reports,
                color: ToolColors.reports,
                label: ReportWords.title,
                detail: ReportWords.savingsRate(
                  wholePercent(income - expense, income),
                ),
                onTap: () => more.open(ReportsPages.reports),
              );
            },
          ),
        );
  }
}
