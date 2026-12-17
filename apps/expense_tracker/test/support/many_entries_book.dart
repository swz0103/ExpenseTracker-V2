import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:storage/storage.dart';

/// The book in [store], opened with the journal kept beside it unless
/// [keepsJournal] is false (as the app opens it since D174).
SqlLedgerDataSource bookSource(
  EncryptedDatabase store,
  DateTime today, {
  bool keepsJournal = true,
}) => SqlLedgerDataSource(
  store,
  clock: FixedClock(UtcInstant(today)),
  keepsJournal: keepsJournal,
);

/// Whether the [i]th entry is an instalment purchase: one in 97, never a
/// transfer, on the card ([fillManyEntries]).
bool isInstalment(int i) => i % 97 == 0 && i % 10 != 0;

/// [count] entries over five years, as a book of many years' bank
/// statements holds them: most a spending with a merchant, half with a
/// note of their own, a tag on every seventh; a transfer in ten, and now
/// and then an instalment purchase on a credit card, the only account
/// one may be paid in instalments from (`InstallmentsOffCard`).
///
/// Added as an import adds them, the write rules checked, so the book
/// the journal is compared with holds them too: whether it was found in
/// parity, as the app finds a valid book. The large book the memory
/// gates open and back up (`heap_gate_test`, `memory_peak_gate_test`);
/// `large_book.dart` is the book of large figures the pages are laid
/// out with.
Future<bool> fillManyEntries(
  SqlLedgerDataSource source,
  int count,
  DateTime today,
) async {
  final ledger = await source.load();
  final accounts = [for (final a in ledger.accounts.all) a.id];
  final spending = [
    for (final c in ledger.categories.forEntries(income: false)) c.name,
  ];
  const card = 'heap-card';
  ledger.entryCommands.addAll(
    [
      for (var i = 0; i < count; i++)
        Entry(
          id: 'e$i',
          date: today.subtract(Duration(days: (count - i) * 1825 ~/ count)),
          type: i % 10 == 0 ? EntryType.transfer : EntryType.expense,
          amount: 40 + i * 37 % 900,
          account: isInstalment(i) ? card : accounts[i % accounts.length],
          to: i % 10 == 0 ? accounts[(i + 1) % accounts.length] : null,
          category: spending[i % spending.length],
          note: i.isEven ? '刷卡 ${i * 7919 % 100003} 號' : '',
          merchant: '店${i * 31 % 300}',
          tags: i % 7 == 0 ? const ['家用'] : const [],
          installments: isInstalment(i) ? 6 : 0,
        ),
    ],
    accounts: [
      const Account(card, '卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
    ],
  );
  await ledger.settled;
  await source.journal.settled;
  return source.journal.lastParity is InParity;
}
