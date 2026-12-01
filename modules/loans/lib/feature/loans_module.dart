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
import 'person_page.dart';

/// The loans and debts module as the app's composition root takes it in:
/// what it adds to the contribution points, and nothing else. The app
/// reaches the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class LoansModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('loans');

  /// The balance sheet's row of the loans taken out: what is left on
  /// them, below nothing.
  static const loansRow = 'loans.loans';

  /// The balance sheet's row of the people paid for (代墊): signed, so a
  /// person the book owes (paid them back more than they were lent)
  /// lowers it. 更多 and 代墊與借貸 show what people owe, the positive
  /// part only ([DebtsReads.owedByPeople]); the two are compared by the
  /// app's parity check (review 46, 12).
  static const peopleRow = 'loans.people';

  /// The module's colour: its button on 更多, its page's accents.
  static const colour = Palette.violet;

  /// The kinds of account the module claims, for the balance sheet and
  /// for their pages, wherever an account is opened from.
  static const kinds = {AccountKind.loan, AccountKind.receivable};

  /// Whether an account of the journal is one the module owns: its tag
  /// is its kind, as the book's accounts are posted. The app checks its
  /// own classification against it (review 46, 1).
  static bool owns(LedgerAccount account) => _kindOf(account) != null;

  static AccountKind? _kindOf(LedgerAccount account) {
    for (final kind in kinds) {
      if (account.tag == kind.name) return kind;
    }
    return null;
  }

  /// Adds the module's contributions to [contributions]: the loan
  /// accounts and the people's accounts claimed for the balance sheet
  /// (the journal values them), its pages, its button on 更多 and the
  /// pages of its accounts. [debts] reads people and loans from the
  /// book a page is given; [host] is what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required DebtsReads Function(BookView book) debts,
  }) {
    contributions.on(sheetClaims)
      ..add(owner, SheetClaim(row: loansRow, claims: _is(AccountKind.loan)))
      ..add(
        owner,
        SheetClaim(row: peopleRow, claims: _is(AccountKind.receivable)),
      );
    contributions.on(ShellPoints.pages)
      ..add(
        owner,
        ShellPage(
          key: LoansPages.debts,
          build: (context, page) =>
              DebtsPage(page: page, debts: debts(page.book)),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: LoansPages.account,
          parent: LoansPages.debts,
          build: (context, page) => accountPage(page, debts(page.book)),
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
            order: 30,
            build: (context, more) {
              final lent = debts(more.book).owedByPeople();
              return ToolButton(
                glyph: Glyph.swap,
                color: colour,
                label: LoansWords.title,
                detail: lent == 0
                    ? LoansWords.nothingOwed
                    : LoansWords.owedOnMore(
                        Shown(more.book.amountsHidden).money(lent),
                      ),
                onTap: () => more.open(LoansPages.debts),
              );
            },
          ),
        );
  }

  /// The page of the account [PageContext.id]: a person's, or a loan's;
  /// nothing for an account gone (the page closes) or of another kind.
  static Widget accountPage(PageContext page, DebtsReads debts) {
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
        personId: id,
      ),
      AccountKind.loan => LoanPage(
        key: ValueKey(('loan', id)),
        page: page,
        debts: debts,
        loanId: id,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  static bool Function(LedgerAccount) _is(AccountKind kind) =>
      (account) => account.tag == kind.name;
}
