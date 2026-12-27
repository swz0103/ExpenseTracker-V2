// The old shapes a record may have. Their figures stay as the app shows
// them; 待檢查紀錄 lists every one for the person to put right, and book
// step 9 puts right by itself those it can (at a rate of the record's
// own day)
// (test/core/ledger/persistence/old_shapes_step_test.dart). Each test
// states what is true now: the kept book of awkward shapes, opened at
// this version, lists its record of that shape, with the plain words of
// the shape and what to do.
import 'dart:io';

import 'package:expense_tracker/src/core/ledger/review/old_shapes.dart';
import 'package:expense_tracker/src/core/messages/review_messages.dart';
import 'package:expense_tracker/src/app/review_list.dart';
import 'package:flutter_test/flutter_test.dart';

import '../scenarios/ledger/review/awkward_book.dart' show openKept;

void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('old-shapes-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  /// The kept book's record of each shape (awkward_book.dart, oldShapes).
  const shapes = [
    (OldShape.foreignWithoutHome, 'usd-bare'),
    (OldShape.crossCurrencyWithoutReceived, 'jpy-bare'),
    (OldShape.incomeUnderSpendingCategory, 'under-food'),
    (OldShape.spendingUnderIncomeCategory, 'under-pay'),
    (OldShape.foreignTransferFee, 'usd-fee'),
    (OldShape.oversoldTrade, 'oversold'),
    (OldShape.tradeWithoutStock, 'no-stock'),
    (OldShape.foreignTrade, 'usd-div'),
    (OldShape.missingAccount, 'gone'),
    (OldShape.instalmentsOffCard, 'bank-instal'),
  ];

  for (final (shape, record) in shapes) {
    test(
      '${shape.name}: its record is listed for review, its figures as they were',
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
      },
    );
  }
}
