import 'package:core/time/utc_days.dart' show dayOf;
import 'package:core/time/work_slice.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_import_reads.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/import_export/model/ledger_imports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/calc/export_file.dart';
import 'package:ledger_import_export/calc/import_file.dart';
import 'package:ledger_import_export/model/import_book.dart';

import '../../../support/seeded_book.dart' as seeded;

/// The export as it was before review 86 (R86-1): every span a pass over
/// the whole book, written on the screen's isolate with the book's own
/// reads of its accounts. The golden the export apart is held to, byte
/// for byte. A month is each day in the order written, as a year is
/// (review 91, R91-5: it was the later written first).
String _before(
  ImportBook book,
  ExportSpan span, {
  required DateTime from,
  required DateTime to,
}) {
  final t = book.today;
  bool within(DateTime d) =>
      !dayOf(d).isBefore(dayOf(from)) && !dayOf(d).isAfter(dayOf(to));
  final entries = switch (span) {
    ExportSpan.month => [
      for (final e in book.entries)
        if (e.date.year == t.year && e.date.month == t.month) e,
    ],
    ExportSpan.year => [
      for (final e in book.entries)
        if (e.date.year == t.year) e,
    ],
    ExportSpan.all => book.entries.toList(),
    ExportSpan.custom => [
      for (final e in book.entries)
        if (within(e.date)) e,
    ],
  };
  return toCsv(book.account, entries);
}

/// Every span of [ledger], and the custom spans [ranges], written apart
/// as the sheet does, against [_before].
Future<void> _same(
  Ledger ledger,
  List<(DateTime, DateTime)> ranges, {
  required Set<String> kinds,
}) async {
  final book = importBookOf(ledger);
  final t = book.today;
  final spans = [
    for (final span in ExportSpan.values)
      if (span != ExportSpan.custom) (span, t, t),
    for (final (from, to) in ranges) (ExportSpan.custom, from, to),
  ];
  for (final (span, from, to) in spans) {
    final entries = exportEntries(book, span, today: t, from: from, to: to);
    final apart = await writeApart(exportOf(book, entries));
    expect(
      apart,
      _before(book, span, from: from, to: to),
      reason: '$span $from–$to',
    );
  }
  // The book held what the golden is meant to cover.
  final all = book.entries;
  bool foreign(String id) => book.account(id).foreign;
  final held = {
    if (all.any((e) => e.isRefund)) 'refund',
    if (all.any((e) => e.type == EntryType.transfer)) 'transfer',
    if (all.any((e) => foreign(e.account) || foreign(e.to ?? e.account)))
      'foreign',
    if (all.any((e) => e.parts.isNotEmpty)) 'split',
  };
  expect(held, containsAll(kinds));
}

void main() {
  const csv =
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-01,支出,120,隨身現金,飲食日常,早餐店\n'
      '2026-10-01,收入,500,新的帳戶,新的分類,\n';

  test('addImport adds an import through the entries\' commands as one '
      'change, and its undo takes all of it back', () {
    final ledger = demoLedger();
    final entries = ledger.entries.length;
    final accounts = ledger.accounts.all.length;
    final found = importCsv(importBookOf(ledger), csv, fallback: 'bank');
    final undo = addImport(ledger.entryCommands, found);
    expect(ledger.entries.length, entries + 2);
    expect(ledger.accounts.all, hasLength(accounts + 1));
    undo();
    expect(ledger.entries.length, entries);
    expect(ledger.accounts.all, hasLength(accounts));
  });

  test('a file read apart reads as one read at once; a slice is not spent '
      'as it starts', () async {
    final apart = await readApart(csv);
    expect(apart.rows?.length, readCsvText(csv).rows?.length);
    expect(apart.rows, isNotEmpty);
    // On a clock the test moves, not the wall's: a host busy elsewhere
    // once held the thread past a slice between the stopwatch starting
    // and the first call, and the test failed under load.
    var time = Duration.zero;
    final due = sliceDue(elapsed: () => time);
    expect(due(), isFalse);
    time = workSlice;
    expect(due(), isFalse, reason: 'a whole slice is not yet spent');
    time += const Duration(microseconds: 1);
    expect(due(), isTrue);
  });

  test('the reads of 匯入與匯出 are the ledger\'s open accounts, and no files '
      'without a backup manager', () {
    final ledger = demoLedger();
    final reads = LedgerImportReads(ledger);
    expect(reads.openAccounts, ledger.accounts.open);
    expect(reads.files, isNull);
    expect(reads.importBook().accounts, ledger.accounts.all);
  });

  test('an export written apart, sent a chunk at a time, is the file '
      'written at once; a short one is written at once; a worker that '
      'fails says so', () async {
    expect(exportApartFrom, lessThan(exportChunk));
    final ledger = demoLedger();
    final book = importBookOf(ledger);
    final spent = book.entries.firstWhere((e) => e.type == EntryType.expense);
    final entries = [
      for (var i = 0; i < exportChunk * 2 + 7; i++) spent.withId('x$i'),
    ];
    final export = exportOf(book, entries);
    expect(await writeApart(export), writeExport(export));
    expect(
      await writeApart(exportOf(book, const [])),
      writeExport(exportOf(book, const [])),
    );
    await expectLater(
      writeApart((accounts: const {}, entries: entries)),
      throwsStateError,
    );
  });

  test('the demo book exports byte for byte as before, each span', () async {
    final ledger = demoLedger();
    final t = ledger.today;
    await _same(
      ledger,
      [
        (DateTime.utc(t.year, t.month - 2, 10), t),
        (DateTime.utc(t.year - 1, 1, 1), DateTime.utc(t.year, 1, 31)),
        (t, t),
      ],
      kinds: {'transfer'},
    );
  });

  test('a generated book of refunds, transfers, foreign currency and '
      'splits exports byte for byte as before, each span', () async {
    final book = seeded.generate(86, 600);
    await _same(
      book.ledger,
      [
        (DateTime.utc(2026, 6, 15), DateTime.utc(2026, 8, 3)),
        (DateTime.utc(2026, 1, 1), DateTime.utc(2026, 12, 31)),
        (DateTime.utc(2026, 9, 30), DateTime.utc(2026, 10, 1)),
      ],
      kinds: {'refund', 'transfer', 'foreign', 'split'},
    );
  });
}
