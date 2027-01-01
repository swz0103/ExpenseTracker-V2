import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/investments_book.dart';
import '../model/words.dart';
import 'holding_page.dart';
import 'investments_page_book.dart';
import 'investments.dart';
import 'investments_looks.dart';
import 'past_page.dart';

/// The investments module's pages.
abstract final class InvestmentsPages {
  /// 投資.
  static const investments = PageKey('investments.investments');

  /// A holding's page, on its code, which returns to 投資.
  static const holding = PageKey('investments.holding');

  /// 過往投資, which returns to 投資.
  static const past = PageKey('investments.past');
}

/// The investments module as the app's composition root takes it in:
/// 投資 and a holding's page, and their button on 更多. The app
/// reaches the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class InvestmentsModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('investments');

  /// Adds the module's contributions to [contributions]: the three pages
  /// and the button on 更多. [reads] reads the investments of the book a
  /// page is given, with the app's quotes when its frame `nav` has them;
  /// [onFees] opens the app's own page of what the broker charges, from
  /// the top of 投資; [looks], what it draws for 過往投資; [host] is what
  /// the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required InvestmentsBook Function(BookView book, ShellNav? nav) reads,
    required void Function(ShellNav nav) onFees,
    required InvestmentsLooks looks,
  }) {
    InvestmentsPageBook bookOf(PageContext page) =>
        InvestmentsPageBook(reads(page.book, page.nav), page.book);
    contributions.on(ShellPoints.pages)
      ..add(
        owner,
        ShellPage(
          key: InvestmentsPages.investments,
          build: (context, page) => InvestmentsPage(
            book: bookOf(page),
            nav: page.nav,
            onFees: () => onFees(page.nav),
          ),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: InvestmentsPages.holding,
          parent: InvestmentsPages.investments,
          build: (context, page) => HoldingPage(
            book: bookOf(page),
            nav: page.nav,
            code: page.id!,
            looks: looks,
          ),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: InvestmentsPages.past,
          parent: InvestmentsPages.investments,
          build: (context, page) => PastInvestmentsPage(
            scope: PastScope(bookOf(page), looks),
            nav: page.nav,
          ),
        ),
      );
    contributions
        .on(ShellPoints.moreEntries)
        .add(
          owner,
          MoreEntry(
            key: 'investments',
            group: MoreGroup.reports,
            order: MoreOrder.investments,
            build: (context, more) {
              final book = InvestmentsPageBook(
                reads(more.book, null),
                more.book,
              );
              final gain = book.reads.marketValue - book.reads.costBasis;
              return ToolButton(
                glyph: Glyph.pie,
                color: ToolColors.investments,
                label: InvestWords.title,
                // Dotted while 隱藏金額 is on, as every figure of the book.
                detail: book.orDots(signed(gain)),
                spokenDetail: book.spoken(gain, sense: AmountSense.gain),
                onTap: () => more.open(InvestmentsPages.investments),
              );
            },
          ),
        );
  }
}
