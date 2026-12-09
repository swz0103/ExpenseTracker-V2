import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/budget_book.dart';
import '../model/words.dart';
import 'budgets_book.dart';
import 'budgets_page.dart';

/// The budgets module's pages.
abstract final class BudgetsPages {
  /// 預算管理.
  static const budgets = PageKey('budgets.budgets');
}

/// The budgets module as the app's composition root takes it in: what it
/// adds to the contribution points, and nothing else. The app reaches
/// the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class BudgetsModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('budgets');

  /// Where 預算管理 stands among the plans' buttons on 更多: first,
  /// before the app's own (10, 20…).
  static const moreOrder = 5;

  /// Adds the module's contributions to [contributions]: 預算管理's page
  /// and its button on 更多, with what is left of the whole budget this
  /// month. [reads] reads the budgets' book from the one a page is
  /// given, and [looks] is what the app draws for it; [host] is what the
  /// app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required BudgetBook Function(BookView book) reads,
    required BudgetsLooks looks,
  }) {
    contributions
        .on(ShellPoints.pages)
        .add(
          owner,
          ShellPage(
            key: BudgetsPages.budgets,
            build: (context, page) => BudgetsPage(
              book: BudgetsBook(reads(page.book), page.book, looks),
              nav: page.nav,
            ),
          ),
        );
    contributions
        .on(ShellPoints.moreEntries)
        .add(
          owner,
          MoreEntry(
            key: 'budgets',
            group: MoreGroup.plans,
            order: moreOrder,
            build: (context, more) {
              final book = reads(more.book);
              final today = book.today;
              final status = book.service.wholeStatus(today.year, today.month);
              // Dotted while 隱藏金額 is on, and read out so too, as every
              // figure of the book (review 116, R116-2).
              final shown = Shown(more.book.amountsHidden);
              return ToolButton(
                glyph: Glyph.gauge,
                color: ToolColors.budgets,
                label: BudgetWords.title,
                detail: status == null
                    ? BudgetWords.notSet
                    : '${looks.lead(status)} '
                          '${shown.money(looks.figure(status))}',
                spokenDetail: status == null
                    ? null
                    : '${looks.lead(status)} '
                          '${shown.spoken(looks.figure(status), sense: AmountSense.plain)}',
                onTap: () => more.open(BudgetsPages.budgets),
              );
            },
          ),
        );
  }
}
