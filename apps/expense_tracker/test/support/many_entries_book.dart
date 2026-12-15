import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:storage/storage.dart';

/// The book in [store], as the app opens it: the journal kept.
SqlLedgerDataSource bookSource(EncryptedDatabase store, DateTime today) =>
    SqlLedgerDataSource(
      store,
      clock: FixedClock(UtcInstant(today)),
      keepsJournal: true,
    );

/// [count] entries over five years in [source], as a book of many years'
/// bank statements holds them: most a spending with a merchant, half
/// with a note of their own, a tag on every seventh; a transfer in ten,
/// a refund and an instalment purchase now and then. The large book the
/// memory gates open and back up (`heap_gate_test`,
/// `memory_peak_gate_test`); `large_book.dart` is the book of large
/// figures the pages are laid out with.
Future<void> fillManyEntries(
  SqlLedgerDataSource source,
  int count,
  DateTime today,
) async {
  final first = await source.load();
  final accounts = [for (final a in first.accounts.all) a.id];
  final spending = [
    for (final c in first.categories.forEntries(income: false)) c.name,
  ];
  const chunk = 50000;
  for (var start = 0; start < count; start += chunk) {
    await source.keep(
      WriteBatch(
        entries: [
          for (var i = start; i < count && i < start + chunk; i++)
            Entry(
              id: 'e$i',
              date: today.subtract(Duration(days: (count - i) * 1825 ~/ count)),
              type: i % 10 == 0 ? EntryType.transfer : EntryType.expense,
              amount: 40 + i * 37 % 900,
              account: accounts[i % accounts.length],
              to: i % 10 == 0 ? accounts[(i + 1) % accounts.length] : null,
              category: spending[i % spending.length],
              note: i.isEven ? '刷卡 ${i * 7919 % 100003} 號' : '',
              merchant: '店${i * 31 % 300}',
              tags: i % 7 == 0 ? const ['家用'] : const [],
              installments: i % 97 == 0 ? 6 : 0,
            ),
        ],
      ),
    );
  }
}
