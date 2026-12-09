/// Review 68 #2: an undo that finds some entries emptied from the trash
/// tells that together with whatever else kept others out; a purchase
/// emptied from the trash takes its refunds there with it (D141).
library;

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/problem_messages.dart';
import 'package:flutter_test/flutter_test.dart';

Entry _buy() => Entry(
  id: 'buy',
  date: DateTime.utc(2026, 9, 20),
  type: EntryType.expense,
  amount: 300,
  account: 'bank',
);

Entry _refund(String id, DateTime day, int amount) => Entry(
  id: id,
  date: day,
  type: EntryType.income,
  amount: amount,
  account: 'bank',
  refundOf: 'buy',
);

Entry _plain(String id, int day) => Entry(
  id: id,
  date: DateTime.utc(2026, 9, day),
  type: EntryType.expense,
  amount: 7,
  account: 'bank',
);

Ledger _book() => Ledger(
  today: DateTime.utc(2026, 10, 1),
  accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
  categories: const [],
  entries: [
    _buy(),
    _refund('ref', DateTime.utc(2026, 9, 22), 100),
    _plain('a', 23),
    _plain('b', 24),
  ],
  holdings: const [],
  budgets: const [],
  recurring: const [],
);

List<String> _trashIds(Ledger l) =>
    [for (final t in l.trash.all) t.entry.id]..sort();

void main() {
  test('R68-2: gone for good is told with the refusal that kept the rest '
      'in the trash', () {
    final l = _book();
    final removed = l.entryCommands.removeAll(['ref', 'b']);
    // A new refund takes what is left of the purchase.
    l.entryCommands.add(_refund('ref2', DateTime.utc(2026, 9, 26), 250));
    l.entryCommands.discardTrashed([
      l.trash.all.firstWhere((t) => t.entry.id == 'b'),
    ]);
    expect(l.entryCommands.restoreAll(removed), isFalse);
    final told = l.problem.value;
    expect(told, isA<GoneForGood>());
    told as GoneForGood;
    expect(told.count, 1);
    expect(told.also, isNotNull);
    final words = actionableProblem(told)!;
    expect(words, startsWith('1 筆已從「最近刪除」永久刪除，無法復原。'));
    expect(words.length, greaterThan('1 筆已從「最近刪除」永久刪除，無法復原。'.length));
  });

  test('R68-2b: a refund emptied with its purchase is told as gone for '
      'good with it (D141)', () {
    final l = _book();
    final removed = l.entryCommands.removeAll(['a', 'b', 'buy']);
    // D127: the refund went with its purchase.
    expect(_trashIds(l), ['a', 'b', 'buy', 'ref']);
    expect(
      l.entryCommands.discardTrashed([
        for (final t in l.trash.all)
          if (t.entry.id == 'b' || t.entry.id == 'buy') t,
      ]),
      3,
    );
    // The refund went for good with its purchase (D141).
    expect(_trashIds(l), ['a']);
    expect(l.entryCommands.restoreAll(removed), isFalse);
    expect(l.entries.byId('a'), isNotNull);
    expect(_trashIds(l), isEmpty);
    final told = l.problem.value;
    expect(told, isA<GoneForGood>());
    expect((told as GoneForGood).count, 3);
  });

  test('review 76, 7: a purchase still live in the book only leaves the '
      'trash; its refund there and its receipt photo stay', () {
    final l = Ledger(
      today: DateTime.utc(2026, 10, 1),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
      categories: const [],
      entries: [_buy()],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      // Back in the book, as by an undo, with its trash record kept.
      trash: [
        Trashed(_buy(), DateTime.utc(2026, 9, 25)),
        Trashed(
          _refund('ref', DateTime.utc(2026, 9, 22), 100),
          DateTime.utc(2026, 9, 25),
        ),
      ],
      receipts: const {'buy': 'buy.jpg'},
    );
    expect(
      l.entryCommands.discardTrashed([
        l.trash.all.firstWhere((t) => t.entry.id == 'buy'),
      ]),
      1,
    );
    expect(_trashIds(l), ['ref']);
    expect(l.entries.byId('buy'), isNotNull);
    expect(l.receipts.of('buy'), 'buy.jpg');
  });
}
