import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:shell/points.dart';

import '../model/card_book.dart';
import 'card_page.dart';
import 'cards_looks.dart';

/// The cards module's pages.
abstract final class CardsPages {
  /// A credit card's page.
  static const card = PageKey('cards.card');
}

/// The cards module as the app's composition root takes it in: a credit
/// card's page, drawn for every card wherever it is opened from
/// (我的帳戶, search, an entry). The app reaches the module's feature only
/// through those points (`lib/src/app/modules.dart` is the one place that
/// names it).
abstract final class CardsModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('cards');

  /// Adds the module's contributions to [contributions]: the card's page,
  /// and that it is the page of every card. [reads] reads the card's
  /// book from the one a page is given, and [looks] is what the app draws
  /// for it; [host] is what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required CardBook Function(BookView book) reads,
    required CardsLooks looks,
  }) {
    contributions
        .on(ShellPoints.pages)
        .add(
          owner,
          ShellPage(
            key: CardsPages.card,
            build: (context, page) => CardPage(
              page: page,
              book: reads(page.book),
              looks: looks,
              accountId: page.id!,
            ),
          ),
        );
    contributions
        .on(ShellPoints.accountPages)
        .add(
          owner,
          AccountPages(kind: AccountKind.card, page: CardsPages.card),
        );
  }
}
