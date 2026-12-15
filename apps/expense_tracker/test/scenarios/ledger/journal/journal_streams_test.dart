import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart' show IntentId, MemoryPostingStore;

/// Review 145 R145-2: a card's billing days changed in the write that
/// keeps a trade (as when an opening catches up several changes at once)
/// posts the card's instalments again from the start. The stock's
/// stream, posted with it, reached the opening position, which the
/// keeper's source did not know: stale, and the whole book posted
/// afresh. Each stream now starts at its own change, and the source
/// knows the openings.
void main() {
  test('a card\'s billing days changed with a trade of a stock held from '
      'the start: posted in the same write, not the whole book', () async {
    final today = DateTime.utc(2026, 10, 20);
    const card = Account(
      'card',
      '信用卡',
      AccountKind.card,
      0,
      closingDay: 20,
      dueDay: 5,
    );
    Entry buy(String id, int day) => Entry(
      id: id,
      date: DateTime.utc(2026, 10, day),
      type: EntryType.buy,
      amount: 60000,
      account: 'bank',
      holding: '2330',
      shares: 100,
    );
    final ledger = Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 900000), card],
      categories: const [],
      entries: [buy('a', 1)],
      holdings: const [
        Holding(
          '2330',
          '台積電',
          shares: 1000,
          price: 600,
          cost: 500000,
          change: 0,
        ),
      ],
      budgets: const [],
      recurring: const [],
    );
    final store = MemoryPostingStore();
    var revision = 1;
    final keeper = JournalKeeper(
      store: store,
      revision: () => revision,
      entrySeqs: () => {
        for (final (i, e) in ledger.entries.all.indexed) e.id: i + 1,
      },
      recordOf: (id) => switch (ledger.entries.byId(id)) {
        final e? => (entry: e, seq: ledger.entries.orderOf(id) + 1),
        null => null,
      },
      isOpen: () => true,
      compares: false,
    )..open(ledger);
    await keeper.settled;
    final opened = keeper.lastReplay;
    expect(opened, isNotNull, reason: 'posted afresh as it opened');
    expect(store.postingsOfIntent(const IntentId('position:2330')), isNotEmpty);

    ledger.entryCommands.add(buy('b', 10));
    revision = 2;
    keeper.kept(
      WriteBatch(
        accounts: [card.copyWith(closingDay: 15)],
        entries: [ledger.entries.byId('b')!],
      ),
    );
    await keeper.settled;
    expect(store.mark, (rules: journalRules, revision: 2));
    expect(keeper.lastReplay, same(opened), reason: 'not posted afresh');
    expect(store.postingsOfIntent(const IntentId('b')), isNotEmpty);
  });
}
