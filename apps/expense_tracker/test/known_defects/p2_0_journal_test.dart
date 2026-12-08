// The old shapes the journal of postings makes visible (work package
// 2.0, JRN-01–10). Decision D47 kept their figures as the app shows them;
// D153 lists every one on 待檢查紀錄 for the person to put right, the
// figures unchanged until they do, and book step 9 puts JRN-01, 02, 05
// (at a rate of the record's own day) and 09 right by itself
// (test/core/ledger/persistence/old_shapes_step_test.dart). Each test
// states what is true now: the kept book of awkward shapes, opened at
// this version, lists its record of that shape, with the plain words of
// the shape and what to do.
import 'dart:io';

import 'package:expense_tracker/src/core/ledger/journal/old_shapes.dart';
import 'package:expense_tracker/src/core/messages/review_messages.dart';
import 'package:expense_tracker/src/features/entries/model/review_list.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/ledger/journal/posted_book.dart';
import '../scenarios/ledger/journal/awkward_book.dart' show openKept;

void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('jrn-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  /// The kept book's record of each shape (awkward_book.dart, oldShapes).
  const shapes = [
    ('JRN-01', OldShape.foreignWithoutHome, 'usd-bare'),
    ('JRN-02', OldShape.crossCurrencyWithoutReceived, 'jpy-bare'),
    ('JRN-03', OldShape.incomeUnderSpendingCategory, 'under-food'),
    ('JRN-04', OldShape.spendingUnderIncomeCategory, 'under-pay'),
    ('JRN-05', OldShape.foreignTransferFee, 'usd-fee'),
    ('JRN-06', OldShape.oversoldTrade, 'oversold'),
    ('JRN-07', OldShape.tradeWithoutStock, 'no-stock'),
    ('JRN-08', OldShape.foreignTrade, 'usd-div'),
    ('JRN-09', OldShape.missingAccount, 'gone'),
    ('JRN-10', OldShape.instalmentsOffCard, 'bank-instal'),
  ];

  for (final (id, shape, record) in shapes) {
    test(
      '$id: its record is listed for review, its figures as they were',
      () async {
        final ledger = await openKept(scratch);
        final listed = [
          for (final i in ReviewList.of(ledger).toFix)
            if (i.entry.id == record) (i.problem, i.action),
        ];
        expect(
          listed,
          contains((
            ReviewMessages.problemOf(shape),
            ReviewMessages.actionOf(shape),
          )),
        );
        // Until it is put right, the journal posts it as the app counts it.
        final parity = await parityOf(ledger);
        expect(parity.shapes[shape], greaterThanOrEqualTo(1));
      },
    );
  }
}
