import 'dart:io';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:expense_tracker/src/app/review_list.dart';
import 'package:flutter_test/flutter_test.dart';

import '../scenarios/ledger/review/awkward_book.dart' show openKept;

/// Each record of an old shape can be put right in 記一筆, the form
/// the review page opens it in: changed as the page says, the form finds
/// no problem, and saved, the record leaves the list.
void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('old-shapes-fix-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  final cases = <(String, void Function(ComposeForm, Ledger))>[
    ('usd-bare', (f, _) => f.home = 480),
    ('jpy-bare', (f, _) => f.received = 22000),
    ('under-food', (f, _) => f.pickCategory('薪水')),
    ('under-pay', (f, _) => f.pickCategory('飲食')),
    ('usd-fee', (f, _) => f.fee = 0),
    ('oversold', (f, l) => f.shares = l.holding('0050')?.shares ?? 0),
    ('no-stock', (f, _) => f.holding = '0050'),
    ('usd-div', (f, _) => f.pickAccount('bank')),
    ('gone', (f, _) => f.pickAccount('bank')),
    // Saved on the bank account as it is: paid at once.
    ('bank-instal', (_, _) {}),
  ];

  for (final (record, change) in cases) {
    test('the form puts $record right', () async {
      final ledger = await openKept(scratch);
      bool listed() =>
          ReviewList.of(ledger).toFix.any((i) => i.entry.id == record);
      expect(listed(), isTrue);
      final entry = ledger.entries.byId(record)!;
      final form = ComposeForm(ledger, type: entry.type, editing: entry);
      change(form, ledger);
      expect(form.problem, isNull);
      ledger.entryCommands.save(form.buildAll(), replacing: form.openedIds);
      expect(listed(), isFalse);
    });
  }
}
