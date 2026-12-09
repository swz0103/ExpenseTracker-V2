import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_postings/model/vocabulary.dart';

import '../../../baseline/baseline_ledger.dart' show entryOf;

/// PRF-01: what the check after a change compares, worked out from the
/// change and from what its records were posted as before and after.
void main() {
  const accounts = [
    Account('bank', '銀行', AccountKind.bank, 0),
    Account('cash', '現金', AccountKind.cash, 0),
    Account('card', '卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
  ];

  Posting posting(String id, AccountId account, Day date) => Posting(
    intent: IntentId(id),
    line: 0,
    account: account,
    amount: 1,
    currency: homeCurrency,
    date: date,
    seq: 1,
  );

  final sept = Day.of(BusinessDate.of(DateTime.utc(2026, 9, 3)));
  final oct = Day.of(BusinessDate.of(DateTime.utc(2026, 10, 2)));

  test('an entry moved to another account and a later day: the account and '
      'the day it left are compared too, from that day on', () {
    final moved = entryOf(
      'e',
      DateTime.utc(2026, 10, 2),
      EntryType.expense,
      100,
      'cash',
      category: '飲食',
    );
    final scope = scopeOfWrite(
      WriteBatch(entries: [moved]),
      postings: [
        // As it was posted before: on the bank, in September.
        posting('e', moneyAccount('bank'), sept),
        posting('e', categoryAccount('food', income: false), sept),
        // As it is posted now.
        posting('e', moneyAccount('cash'), oct),
      ],
      unknownGone: false,
      accounts: accounts,
    );
    expect(scope.accounts, {'bank', 'cash'});
    expect(scope.months, {sept.monthKey, oct.monthKey});
    expect(scope.since, sept.ymd);
    expect(scope.codes, isEmpty);
  });

  test('an entry taken away is known from its postings: its account, its '
      'day and the card\'s instalments waiting to be billed', () {
    final scope = scopeOfWrite(
      WriteBatch(dropped: const [(Collection.entry, 'e')]),
      postings: [
        posting('e', pendingInstalments(moneyAccount('card')), oct),
        posting('e', holdingAccount('2330'), oct),
      ],
      unknownGone: false,
      accounts: accounts,
    );
    expect(scope.accounts, {'card'});
    expect(scope.codes, {'2330'});
    expect(scope.since, oct.ymd);
  });

  test('everything, or the whole history, where a change is not known '
      'well enough', () {
    final gone = WriteBatch(dropped: const [(Collection.entry, 'e')]);
    // Not in the journal before: where it was is not known.
    expect(
      scopeOfWrite(gone, postings: [], unknownGone: true, accounts: accounts),
      everything,
    );
    // Too many to read back.
    expect(
      scopeOfWrite(gone, postings: null, unknownGone: false, accounts: []),
      everything,
    );
    expect(
      scopeOfWrite(
        WriteBatch(categories: [Category('飲食', 'food', 0)]),
        postings: [],
        unknownGone: false,
        accounts: accounts,
      ),
      everything,
    );
    // An account changed: its whole history.
    final opened = scopeOfWrite(
      WriteBatch(accounts: const [Account('bank', '銀行', AccountKind.bank, 9)]),
      postings: [posting('open', moneyAccount('bank'), Day.beforeAll)],
      unknownGone: false,
      accounts: accounts,
    );
    expect(opened.accounts, {'bank'});
    expect(opened.since, isNull);
    // Many entries, not read back: theirs, over their whole history.
    final many = scopeOfWrite(
      WriteBatch(
        entries: [
          entryOf('a', DateTime.utc(2026, 10, 2), EntryType.expense, 1, 'cash'),
        ],
      ),
      postings: null,
      unknownGone: false,
      accounts: accounts,
    );
    expect(many.accounts, {'cash'});
    expect(many.since, isNull);
  });
}
