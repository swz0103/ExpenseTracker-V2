/// R12: a CSV of many lines does not hold the screen still: it is read
/// as CSV on a worker isolate and its lines a slice at a time. Measured
/// as the longest the isolate is held, against the same file imported
/// at once, so it holds on any machine, judged on interleaved pairs the
/// host did not stall (held.dart, `shareOf`); the limit is the one the
/// batch writes keep (batch_write_gate_test.dart, 0.045).
@Tags(['timing'])
library;

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/ledger_import_reads.dart';
import 'package:expense_tracker/src/features/import_export/model/ledger_imports.dart';
import 'package:ledger_import_export/ledger_import_export.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/held.dart';
import '../support/timing_gate.dart';

void main() {
  const limit = 0.045;

  /// 100,000 lines, a category of its own every fifth one (the slow path
  /// review 12 found: categories looked for line by line); every tenth a
  /// refund with no 退款對象 and every fiftieth a transfer into the loan
  /// with interest (review 86 R86-2: each was a pass over the book and
  /// the lines read so far).
  final text = StringBuffer('日期,類型,金額,帳戶,轉入帳戶,分類,商家,備註,手續費\n');
  for (var i = 0; i < 100000; i++) {
    final day = '2026-${1 + i % 9}-${1 + i % 28}';
    text.write(switch (i) {
      _ when i % 10 == 3 =>
        '$day,退款,${1 + i % 40},隨身現金,,,店${(i + 1) % 30},第 $i 筆,\n',
      _ when i % 50 == 7 =>
        '$day,轉帳,${1000 + i % 900},日常銀行,車貸,,,第 $i 筆,${10 + i % 90}\n',
      _ =>
        '$day,支出,${1 + i % 900},隨身現金,,分類${i ~/ 5},店${i % 30},'
            '第 $i 筆,\n',
    });
  }
  final csv = text.toString();

  test('100,000 lines imported apart hold the screen under 4.5% of the '
      'import at once', () async {
    // The book is made before the clock runs: only the import is timed.
    // Interleaved pairs, the one apart first in each (held.dart).
    await timingGate(
      'import_block',
      () => shareOf(
        apart: () {
          final book = importBookOf(demoLedger());
          return timeHeld(
            () => importCsvApart(
              book,
              csv,
              fallback: 'cash',
              apart: readApart,
              due: sliceDue(),
            ),
          );
        },
        whole: () {
          final book = importBookOf(demoLedger());
          return timeHeld(() async => importCsv(book, csv, fallback: 'cash'));
        },
        limit: limit,
      ),
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}
