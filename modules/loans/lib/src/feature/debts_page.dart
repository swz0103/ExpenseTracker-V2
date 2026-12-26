import 'package:design/design_system.dart';
import 'package:design/dialogs.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show EntryType;
import 'package:shell/book.dart';

import '../model/debts_reads.dart';
import '../model/words.dart';
import 'advance_look.dart';
import 'debts_loan_card.dart';
import 'loan_reading.dart';
import 'loans_looks.dart';
import 'person_row.dart';

/// The module's pages, by key: 代墊與借貸 itself, the page of one person
/// paid for or one loan, and the people who owe nothing now; each returns
/// to the first.
abstract final class LoansPages {
  static const debts = PageKey('loans.debts');
  static const account = PageKey('loans.account');
  static const settled = PageKey('loans.settled');
}

/// Whether nothing is owed either way between the person and the book,
/// now or once what is dated ahead has come: one with money still to go
/// out is not done with.
bool isSettled(BookView book, String person) =>
    book.balance(person) == 0 && book.finalBalance(person) == 0;

/// 代墊與借貸: money paid for people and loans, kept apart from 帳戶
/// as investments are. On top, both ways apart (別人欠你 | 你還欠: a small
/// sum lent and a mortgage do not add up to anything); then a row for
/// each person with 收回 on it, and a card for each loan with how far it
/// is paid and when it asks for money next.
class DebtsPage extends StatelessWidget {
  const DebtsPage({
    super.key,
    required this.page,
    required this.debts,
    required this.looks,
  });

  final PageContext page;
  final DebtsReads debts;
  final LoansLooks looks;

  BookView get _book => page.book;
  ShellNav get _nav => page.nav;

  /// Opens the composer on what [person] pays back: all they owe, to
  /// change when it is less.
  void _collect(String person) => _nav.compose(
    type: EntryType.transfer,
    draft: _book.transferDrafts.payBack(person, owed: _book.balance(person)),
  );

  /// Asks whom money is paid for, one of the people or someone new, and
  /// opens the composer on it. A name typed that a person already has is
  /// that person, not a second of the name.
  Future<void> _payForSomeone(BuildContext context) async {
    const adding = '';
    final people = debts.peopleOwing();
    var person = people.isEmpty
        ? adding
        : await chooseOne<String>(
            context,
            [...people, adding],
            title: LoansWords.payForWhom,
            label: (id) =>
                id == adding ? Words.addPerson : _book.account(id).name,
          );
    if (person == null || !context.mounted) return;
    if (person == adding) {
      final name = await askText(context, LoansWords.newPersonName);
      if (name == null || !context.mounted) return;
      person =
          people.where((id) => _book.account(id).name == name).firstOrNull ??
          looks.addPerson(_book, name);
    }
    await _nav.compose(
      type: EntryType.transfer,
      draft: _book.transferDrafts.lend(person),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Balances of people and loans, foreign ones valued at the rates.
      listenable: _book.watch(const {
        BookTopic.entries,
        BookTopic.accounts,
        BookTopic.market,
      }),
      builder: (context, _) {
        final everyone = debts.peopleOwing();
        // The rest are settled, on a page of their own.
        final people = [
          for (final id in everyone)
            if (!isSettled(_book, id)) id,
        ];
        final settled = everyone.length - people.length;
        final archived = debts.archived().length;
        final loans = debts.openLoans();
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(
            LoansWords.title,
            onBack: _nav.back,
            actions: [
              HeaderButton(
                glyph: Glyph.add,
                label: LoansWords.addLoan,
                onTap: () => page.edits.addLoan(context),
              ),
            ],
          ),
          children: [
            _bothWays(people, loans.length),
            _peopleTitle(people.length, settled, archived),
            if (people.isEmpty)
              EmptyState.inline(
                settled > 0 ? LoansWords.allSettled : LoansWords.noPeopleYet,
              ),
            for (final id in people) ...[
              _person(id),
              const SizedBox(height: Space.s2),
            ],
            DashedButton(
              label: LoansWords.payForSomeone,
              onTap: () => _payForSomeone(context),
            ),
            SectionTitle(
              LoansWords.loansHeading(countOf(loans.length, CountUnit.entries)),
            ),
            if (loans.isEmpty) const EmptyState.inline(LoansWords.noLoansYet),
            for (final id in loans)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.s2),
                child: DebtLoanCard(
                  shown: Shown(_book.amountsHidden),
                  share: debts.paidShare(id),
                  reading: LoanReading(
                    _book.account(id),
                    owed: debts.owedOn(id),
                    today: _book.today,
                  ),
                  onTap: () => _nav.open(LoansPages.account, id: id),
                ),
              ),
          ],
        );
      },
    );
  }

  /// 代墊 · N 人, with the way to the [settled] and the [archived] ones at
  /// its end.
  Widget _peopleTitle(int people, int settled, int archived) => SectionTitle(
    LoansWords.peopleHeading(countOf(people, CountUnit.people)),
    trailing: settled + archived == 0
        ? null
        : Padding(
            padding: const EdgeInsets.only(left: Space.s2),
            child: SmallLink(
              settled > 0
                  ? LoansWords.settledPeople(countOf(settled, CountUnit.people))
                  : LoansWords.archivedOnes(countOf(archived, CountUnit.items)),
              () => _nav.open(LoansPages.settled),
              inset: 0,
            ),
          ),
  );

  /// 別人欠你 | 你還欠, in NT$: people and loans kept in other currencies
  /// at home.
  Widget _bothWays(List<String> people, int loans) {
    final shown = Shown(_book.amountsHidden);
    final lent = debts.owedByPeople();
    // What someone paid back too much is owed to them (A56, G36).
    final borrowed = debts.owedOnLoans() + debts.owedToPeople();
    final owed = [
      for (final id in people)
        if (_book.balance(id) < 0) id,
    ];
    final owing = [
      for (final id in people)
        if (debts.owedFrom(id) > 0) id,
    ];
    return FigureColumns([
      FigureColumn(
        label: LoansWords.owedToYou,
        value: shown.money(lent),
        spoken: shown.spoken(lent, sense: AmountSense.plain),
        color: lent > 0 ? AppColors.positive : null,
        sub: owing.isEmpty
            ? LoansWords.nothingOwed
            : LoansWords.together([
                countOf(owing.length, CountUnit.people),
                _age(owing),
              ]),
      ),
      FigureColumn(
        label: LoansWords.youOwe,
        value: shown.money(borrowed),
        spoken: shown.spoken(borrowed, sense: AmountSense.plain),
        color: borrowed > 0 ? AppColors.negative : null,
        sub: LoansWords.together([
          if (loans > 0 || owed.isEmpty)
            LoansWords.loanCount(countOf(loans, CountUnit.entries)),
          if (owed.isNotEmpty) countOf(owed.length, CountUnit.people),
        ]),
      ),
    ]);
  }

  /// How long the oldest sum any of [people] owes has waited.
  String? _age(List<String> people) {
    final oldest = oldestOwed([
      for (final id in people)
        for (final (sum, _) in debts.owedBy(id)) sum,
    ]);
    return oldest == null ? null : oldestAge(_book.today, oldest);
  }

  Widget _person(String id) {
    final shown = Shown(_book.amountsHidden);
    final person = _book.account(id);
    final balance = _book.balance(id);
    final age = _age([id]);
    // In the person's own currency (review 41): US$125 is not 12,500.
    String owed(String amount) => switch (balance) {
      > 0 => LoansWords.owesAmount(amount),
      < 0 => LoansWords.youOweAmount(amount),
      // Only what is dated ahead.
      _ => LoansWords.nothingOwed,
    };
    return PersonRow(
      name: person.name,
      lines: [owed(shown.moneyIn(balance.abs(), person.currency)), ?age],
      spoken: [
        owed(
          shown.spoken(
            balance.abs(),
            currency: person.currency,
            sense: AmountSense.plain,
          ),
        ),
        ?age,
      ],
      onTap: () => _nav.open(LoansPages.account, id: id),
      action: balance > 0
          ? (
              word: LoansWords.collect,
              spoken: LoansWords.collectFrom(person.name),
              onTap: () => _collect(id),
            )
          : null,
    );
  }
}
