import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/calc/bill.dart';
import 'package:ledger_captures/src/calc/pdf/pdf_file.dart';
import 'package:ledger_captures/src/calc/pdf/pdf_text.dart';

import '../support/bill_pdf.dart';

/// The bill [pages] make, sent on 9 December 2026.
CardBill? billIn(List<List<Drawn>> pages, {DateTime? sent}) => billOn(
  linesOf(
    PdfFile(billPdf(pages), inflate: zlib.decode, password: 'A123456789'),
  ),
  sent: sent ?? DateTime.utc(2026, 12, 9, 11, 7),
);

void main() {
  test('each line of the bill, on both its pages, but for what was paid', () {
    final bill = billIn(
      billPages(
        [billRow('12/05', '早餐店', '120', posted: '12/07')],
        more: [billRow('11/28', '測試書店－測試分店', '1,450')],
        total: '1,570',
      ),
    )!;
    expect(bill.off, 0);
    final [one, two] = bill.lines;
    expect(
      (one.amount, one.day, one.shop, one.lastFour),
      (120, DateTime.utc(2026, 12, 5), '早餐店', '1234'),
    );
    expect((one.charge, one.abroad, one.whole), (false, false, null));
    expect(one.words, '12/05 12/07 早餐店 120 1234 TW TWD');
    expect((two.amount, two.shop), (1450, '測試書店－測試分店'));
  });

  test('a day after the bill was sent is one of the year before', () {
    final bill = billIn(
      billPages([
        billRow('12/31', '早餐店', '60'),
        billRow('01/02', '早餐店', '60'),
        billRow('02/30', '早餐店', '60'),
      ], total: '180'),
      sent: DateTime.utc(2027, 1, 9),
    )!;
    expect(
      [for (final line in bill.lines) line.day],
      [DateTime.utc(2026, 12, 31), DateTime.utc(2027, 1, 2), null],
    );
  });

  test("the bank's own charges are told by what they are for", () {
    final bill = billIn(
      billPages([
        feeRow('12/05', '國外交易手續費 -STREAM', '6'),
        feeRow('12/06', '測試店分期利息 05/12', '31'),
        billRow('12/05', 'STREAM*SHOW', '390', country: 'US', currency: 'USD'),
      ], total: '427'),
    )!;
    expect(
      [for (final l in bill.lines) (l.shop, l.charge, l.abroad)],
      [
        ('國外交易手續費', true, false),
        ('測試店分期利息', true, false),
        ('STREAM*SHOW', false, true),
      ],
    );
  });

  test('an instalment is dated as it was charged, and knows the whole', () {
    final bill = billIn(
      billPages(
        [
          billRow('08/03', '測試商城－app 05/12', '417', posted: '12/05'),
          billRow('08/04', '別的店 02/06', '100', posted: '12/06'),
        ],
        total: '517',
        plans: [('115/08/03', '測試商城－app 05-12', '4,999')],
      ),
    )!;
    final [one, two] = bill.lines;
    expect((one.shop, one.day), ('測試商城－app', DateTime.utc(2026, 12, 5)));
    expect(one.whole, (day: DateTime.utc(2026, 8, 3), amount: 4999));
    expect((two.shop, two.whole), ('別的店', null));
  });

  test('money given back, and an amount that is none, keep their words', () {
    final bill = billIn(
      billPages([
        billRow('12/05', '早餐店', '-60'),
        billRow('12/05', '早餐店', '六十'),
      ], total: '0'),
    )!;
    expect([for (final l in bill.lines) l.amount], [-60, null]);
    expect(bill.lines.last.words, '12/05 12/05 早餐店 六十 1234 TW TWD');
    // What it adds up to cannot be told.
    expect(bill.off, isNull);
  });

  test('how far the total is from the lines is told', () {
    final bill = billIn(
      billPages([billRow('12/05', '早餐店', '120')], before: '900', total: '50'),
    )!;
    expect(bill.off, 50 - (900 - 1000 + 120));
  });

  test('a file with no such table is no bill', () {
    expect(
      billIn([
        [(40, 700, '綜合對帳單', 60), (40, 680, '12/05', 21)],
      ]),
      isNull,
    );
  });
}
