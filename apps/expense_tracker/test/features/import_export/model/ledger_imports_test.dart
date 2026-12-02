import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_import_reads.dart';
import 'package:expense_tracker/src/features/import_export/model/ledger_imports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/calc/import_file.dart';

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
    expect(sliceDue()(), isFalse);
  });

  test('the reads of 匯入與匯出 are the ledger\'s open accounts, and no files '
      'without a backup manager', () {
    final ledger = demoLedger();
    final reads = LedgerImportReads(ledger);
    expect(reads.openAccounts, ledger.accounts.open);
    expect(reads.files, isNull);
    expect(reads.importBook().accounts, ledger.accounts.all);
  });
}
