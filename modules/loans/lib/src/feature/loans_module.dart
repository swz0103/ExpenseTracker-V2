import 'package:design/design_system.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:shell/points.dart';

import '../model/debts_reads.dart';
import '../model/words.dart';
import 'debts_page.dart';
import 'loan_page.dart';
import 'loans_looks.dart';
import 'person_page.dart';
import 'settled_page.dart';

/// The loans and debts module as the app's composition root takes it in:
/// what it adds to the contribution points, and nothing else. The app
/// reaches the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class LoansModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('loans');

  /// The kinds of account the module claims, for their pages, wherever
  /// an account is opened from.
  static const kinds = {AccountKind.loan, AccountKind.receivable};

  /// Adds the module's contributions to [contributions]: its pages, its
  /// button on 更多 and the pages of its accounts. [debts] reads people
  /// and loans from the book a page is given; [looks] is what the app
  /// draws on the pages; [host] is what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required DebtsReads Function(BookView book) debts,
    required LoansLooks looks,
  }) {
    contributions.on(ShellPoints.pages)
      ..add(
        owner,
        ShellPage(
          key: LoansPages.debts,
          build: (context, page) =>
              DebtsPage(page: page, debts: debts(page.book), looks: looks),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: LoansPages.account,
          parent: LoansPages.debts,
          build: (context, page) => accountPage(page, debts(page.book), looks),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: LoansPages.settled,
          parent: LoansPages.debts,
          build: (context, page) =>
              SettledPage(page: page, debts: debts(page.book)),
        ),
      );
    for (final kind in kinds) {
      contributions
          .on(ShellPoints.accountPages)
          .add(owner, AccountPages(kind: kind, page: LoansPages.account));
    }
    contributions
        .on(ShellPoints.moreEntries)
        .add(
          owner,
          MoreEntry(
            key: 'loans',
            group: MoreGroup.plans,
            order: MoreOrder.loans,
            build: (context, more) {
              final reads = debts(more.book);
              final lent = reads.owedByPeople();
              final owing = reads.owedOnLoans() + reads.owedToPeople();
              final shown = Shown(more.book.amountsHidden);
              return ToolButton(
                glyph: Glyph.swap,
                color: ToolColors.loans,
                label: LoansWords.title,
                // One fits: what is to be collected, else what is owed,
                // never 沒有欠款 beside a loan (A56, G19).
                detail: lent > 0
                    ? LoansWords.owesAmount(shown.money(lent))
                    : owing > 0
                    ? LoansWords.youOweAmount(shown.money(owing))
                    : LoansWords.nothingOwed,
                onTap: () => more.open(LoansPages.debts),
              );
            },
          ),
        );
  }

  /// The page of the account [PageContext.id]: a person's, or a loan's;
  /// nothing for an account gone (the page closes) or of another kind.
  static Widget accountPage(
    PageContext page,
    DebtsReads debts,
    LoansLooks looks,
  ) {
    final id = page.id;
    if (id == null || !page.book.contains(id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => page.nav.back());
      return const SizedBox.shrink();
    }
    return switch (page.book.account(id).kind) {
      AccountKind.receivable => PersonPage(
        key: ValueKey(('person', id)),
        page: page,
        debts: debts,
        looks: looks,
        personId: id,
      ),
      AccountKind.loan => LoanPage(
        key: ValueKey(('loan', id)),
        page: page,
        debts: debts,
        looks: looks,
        loanId: id,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
