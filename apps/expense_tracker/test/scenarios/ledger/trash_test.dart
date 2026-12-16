import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a deleted entry waits in the trash and comes back as it was', () {
    final ledger = demoLedger();
    final entry = ledger.entries.all.firstWhere(
      (e) => e.type == EntryType.expense && e.recurring == null,
    );
    final count = ledger.entries.length;
    final place = ledger.entries.all.indexOf(entry);
    final removed = ledger.entryCommands.remove(entry.id)!;
    expect(ledger.trash.all.single.entry, same(removed));
    expect(ledger.trash.all.single.on, ledger.today);

    ledger.entryCommands.restoreTrashed(ledger.trash.all.single);
    expect(ledger.trash.all, isEmpty);
    expect(ledger.entries.all, hasLength(count));
    // Back in its own place, not last (D75).
    final back = ledger.entries.all[place];
    expect(back.id, entry.id);
    expect(
      (back.amount, back.account, back.date),
      (entry.amount, entry.account, entry.date),
    );
  });

  test('D77: the day turning with the app open takes out what the trash '
      'no longer keeps, with its photo', () {
    // Opened the day the later one was deleted: none deleted after today
    // (one would count as deleted today, review 119).
    var now = DateTime.utc(2026, 10, 2);
    Entry spend(String id) => Entry(
      id: id,
      date: DateTime.utc(2026, 9, 30),
      type: EntryType.expense,
      amount: 100,
      account: 'bank',
    );
    // The trash's count begins on Oct 2; the old one deleted a day before.
    final count = TrashClock.byDay(() => now);
    final ledger = Ledger(
      today: now,
      clock: () => now,
      trashClock: count,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trash: [
        Trashed(
          spend('old'),
          DateTime.utc(2026, 10, 1),
          since: (clock: count.id, at: const Duration(days: -1)),
        ),
        Trashed(
          spend('new'),
          DateTime.utc(2026, 10, 2),
          since: (clock: count.id, at: Duration.zero),
        ),
      ],
      receipts: const {'old': 'old.jpg'},
    );
    // Till Oct 30 both still kept, the app returned to each day.
    for (var day = 3; day <= 30; day++) {
      now = DateTime.utc(2026, 10, day);
      ledger.checkDay();
    }
    expect(ledger.trash.all, hasLength(2));
    // Oct 31: 30 days after Oct 1.
    now = DateTime.utc(2026, 10, 31);
    ledger.checkDay();
    expect([for (final t in ledger.trash.all) t.entry.id], ['new']);
    expect(ledger.receipts.of('old'), isNull);
    expect(ledger.entryCommands.expireTrash(), 0);
  });

  test('an undone delete leaves the trash', () {
    final ledger = demoLedger();
    final entry = ledger.entries.all.firstWhere(
      (e) => e.type == EntryType.expense,
    );
    final removed = ledger.entryCommands.remove(entry.id)!;
    ledger.entryCommands.restore(removed);
    expect(ledger.trash.all, isEmpty);
  });

  test('every field of an entry survives its JSON', () {
    final entry = Entry(
      id: 'a1',
      date: DateTime.utc(2026, 10, 3),
      type: EntryType.expense,
      amount: 1250,
      account: 'card',
      category: '飲食日常',
      note: '聚餐',
      merchant: '好市多',
      tags: const ['家用', '旅遊'],
      parts: const [('飲食日常', 1000), ('居家生活', 250)],
      fee: 3,
      installments: 3,
      home: 1250,
    );
    final back = entryFromJson(entryToJson(entry));
    expect(entryToJson(back), entryToJson(entry));
    expect(back.parts, entry.parts);
    final trade = Entry(
      id: 'b2',
      date: DateTime.utc(2026, 9, 12),
      type: EntryType.sell,
      recurring: 'rent',
      amount: 33500,
      account: 'bank',
      to: 'x',
      holding: '0050',
      shares: -500,
      tax: 33,
      refundOf: 'r',
      average: true,
      split: true,
      received: 7,
    );
    expect(entryToJson(entryFromJson(entryToJson(trade))), entryToJson(trade));
  });
}
