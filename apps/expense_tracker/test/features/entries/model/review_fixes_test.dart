import 'dart:io';

import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:expense_tracker/src/features/entries/model/review_list.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../core/ledger/journal/posted_book.dart';
import '../../../scenarios/ledger/journal/awkward_book.dart' show openKept;

/// D153: each record of an old shape can be put right in 記一筆, the form
/// the review page opens it in: changed as the page says, the form finds
/// no problem, and saved, the record leaves the list and the journal
/// still agrees with every figure of the app.
void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('jrn-fix-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  final cases = <(String, String, void Function(ComposeForm, Ledger))>[
    ('JRN-01', 'usd-bare', (f, _) => f.home = 480),
    ('JRN-02', 'jpy-bare', (f, _) => f.received = 22000),
    ('JRN-03', 'under-food', (f, _) => f.pickCategory('薪水')),
    ('JRN-04', 'under-pay', (f, _) => f.pickCategory('飲食')),
    ('JRN-05', 'usd-fee', (f, _) => f.fee = 0),
    ('JRN-06', 'oversold', (f, l) => f.shares = l.holding('0050')?.shares ?? 0),
    ('JRN-07', 'no-stock', (f, _) => f.holding = '0050'),
    ('JRN-08', 'usd-div', (f, _) => f.pickAccount('bank')),
    ('JRN-09', 'gone', (f, _) => f.pickAccount('bank')),
    // Saved on the bank account as it is: paid at once.
    ('JRN-10', 'bank-instal', (_, _) {}),
  ];

  for (final (id, record, change) in cases) {
    test('$id: the form puts $record right', () async {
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
      expect(await parityOf(ledger), isA<InParity>());
    });
  }
}
