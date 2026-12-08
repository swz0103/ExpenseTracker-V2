import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/investments_book.dart';
import '../model/words.dart';
import 'holding_page.dart';
import 'investments.dart';

/// The investments module's pages.
abstract final class InvestmentsPages {
  /// 投資與股息.
  static const investments = PageKey('investments.investments');

  /// A holding's page, on its code, which returns to 投資與股息.
  static const holding = PageKey('investments.holding');
}

/// The investments module as the app's composition root takes it in:
/// 投資與股息 and a holding's page, and their button on 更多. The app
/// reaches the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class InvestmentsModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('investments');

  /// Where 投資與股息 stands on 更多: first of the app's own in its group,
  /// after the reports module's 財務報表.
  static const moreOrder = 10;

  /// Adds the module's contributions to [contributions]: the two pages
  /// and the button on 更多. [reads] reads the investments of the book a
  /// page is given, with the app's quotes when its frame `nav` has them;
  /// [host] is what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required InvestmentsBook Function(BookView book, ShellNav? nav) reads,
  }) {
    contributions.on(ShellPoints.pages)
      ..add(
        owner,
        ShellPage(
          key: InvestmentsPages.investments,
          build: (context, page) => InvestmentsPage(
            book: reads(page.book, page.nav),
            view: page.book,
            nav: page.nav,
          ),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: InvestmentsPages.holding,
          parent: InvestmentsPages.investments,
          build: (context, page) => HoldingPage(
            book: reads(page.book, page.nav),
            view: page.book,
            nav: page.nav,
            code: page.id!,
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
            order: moreOrder,
            build: (context, more) {
              final book = reads(more.book, null);
              final gain = book.marketValue - book.costBasis;
              return ToolButton(
                glyph: Glyph.pie,
                color: ToolColors.investments,
                label: InvestWords.title,
                // Dotted while 隱藏金額 is on, as every figure of the book
                // (review 98, R98-4).
                detail: book.orDots(signed(gain)),
                spokenDetail: book.spoken(gain),
                onTap: () => more.open(InvestmentsPages.investments),
              );
            },
          ),
        );
  }
}
