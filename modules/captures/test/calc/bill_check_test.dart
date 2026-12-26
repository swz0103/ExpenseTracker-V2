import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/calc/bill.dart';
import 'package:ledger_captures/src/calc/bill_check.dart';
import 'package:ledger_captures/ledger_captures.dart' show BillFound;
import 'package:ledger_entries/model/capture.dart';

import '../support/fake_book.dart';

BillLine line({
  int? amount = 75,
  int day = 20,
  String shop = '早餐店',
  String? lastFour = '1234',
  bool abroad = false,
  bool charge = false,
  ({DateTime day, int amount})? whole,
}) => BillLine(
  amount: amount,
  day: DateTime.utc(2026, 12, day),
  shop: shop,
  lastFour: lastFour,
  abroad: abroad,
  charge: charge,
  whole: whole,
  words: '$shop $amount',
);

BillLine fee(int amount, {int day = 20, String shop = '國外交易手續費'}) =>
    line(amount: amount, day: day, shop: shop, charge: true);

void main() {
  final sent = DateTime.utc(2026, 12, 24, 11, 7);
  List<Capture> asked(FakeBook book, List<BillLine> lines, {int? off = 0}) =>
      newOn(
        (lines: lines, off: off),
        book,
        source: (place) => CaptureSource('b.$place', 'cathayBill'),
        sent: sent,
      );
  List<String> ids(FakeBook book, List<BillLine> lines) => [
    for (final c in asked(book, lines)) c.id,
  ];

  test('a purchase the book does not have is asked about as it stands', () {
    final [one] = asked(FakeBook(), [line(shop: 'ＡＢＣ早餐店')]);
    expect((one.id, one.amount, one.merchant), ('b.0', 75, 'ABC早餐店'));
    expect((one.at, one.lastFour), (DateTime.utc(2026, 12, 20), '1234'));
    expect(one.sources, [const CaptureSource('b.0', 'cathayBill')]);
  });

  test('one written by hand is not, up to three days away, once for each', () {
    for (final (day, known) in [
      (16, false),
      (17, true),
      (23, true),
      (24, false),
    ]) {
      final book = FakeBook([], [written('e', day: day)]);
      expect(ids(book, [line()]), known ? isEmpty : ['b.0'], reason: '$day');
    }
    final book = FakeBook([], [written('e')]);
    expect(ids(book, [line(), line()]), ['b.1']);
    expect(ids(book, [line(amount: 76)]), ['b.0']);
  });

  test('nor one on a card that can be it, but on another it is', () {
    FakeBook on(String account) =>
        FakeBook([], [written('e', account: account)]);
    expect(ids(on('cube'), [line()]), isEmpty);
    expect(ids(on('cube'), [line(lastFour: '5678')]), ['b.0']);
    expect(ids(on('other'), [line(lastFour: '5678')]), isEmpty);
  });

  test('of two alike, the one nearest in days is the one in the book', () {
    final book = FakeBook([], [written('e', day: 20)]);
    expect(ids(book, [line(day: 18), line(day: 20), line(day: 21)]), [
      'b.0',
      'b.2',
    ]);
  });

  test('one heard of is told of by the bill as well, with its shop, '
      'whatever was done with it', () {
    for (final state in CaptureState.values) {
      final book = FakeBook([
        captureOf('m.0', merchant: '', kind: '餐飲', state: state),
      ]);
      final [one] = asked(book, [line()]);
      expect((one.id, one.merchant), ('m.0', '早餐店'));
      expect(one.sources, [const CaptureSource('b.0', 'cathayBill')]);
    }
  });

  test('its entry is not taken for a second purchase', () {
    final heard = captureOf('m.0', state: CaptureState.booked);
    final book = FakeBook([heard], [written(heard.entryId, account: 'cube')]);
    expect(ids(book, [line(), line()]), ['m.0', 'b.1']);
  });

  test('one heard of on another card, or not read, is none of them; an '
      "e-invoice's entry is one", () {
    expect(ids(FakeBook([captureOf('m', lastFour: '5678')]), [line()]), [
      'b.0',
    ]);
    expect(ids(FakeBook([captureOf('m', lastFour: null)]), [line()]), ['m']);
    // The number a phone pays with the same card under.
    final phone = FakeBook([captureOf('m', lastFour: '5678')])
      ..endsIn('cube', '5678');
    expect(ids(phone, [line()]), ['m']);
    expect(ids(FakeBook([captureOf('m', text: '…')]), [line()]), ['b.0']);
    final invoice = invoiced('i', state: CaptureState.booked);
    expect(ids(FakeBook([invoice]), [line()]), ['b.0']);
    expect(
      ids(FakeBook([invoice], [written(invoice.entryId)]), [line()]),
      isEmpty,
    );
  });

  test('what one abroad came to may have moved a little since', () {
    for (final (amount, abroad, known) in [
      (1000, false, true),
      (1010, false, false),
      (1010, true, true),
      (950, true, true),
      (1060, true, false),
    ]) {
      final book = FakeBook([captureOf('m', amount: amount)]);
      expect(ids(book, [line(amount: 1000, abroad: abroad)]), [
        known ? 'm' : 'b.0',
      ], reason: '$amount $abroad');
    }
  });

  test('the fees of a kind are one, on the last of their days, without '
      'those in the book', () {
    final book = FakeBook([], [written('e', amount: 9, day: 12)]);
    final all = asked(book, [
      fee(6, day: 10),
      line(),
      fee(4, day: 14),
      fee(9, day: 12),
      fee(5, day: 11),
      fee(31, shop: '分期利息'),
    ]);
    expect(
      [for (final c in all) (c.id, c.merchant, c.amount, c.at.day)],
      [
        ('b.1', '早餐店', 75, 20),
        ('b.0', '國外交易手續費', 15, 14),
        ('b.5', '分期利息', 31, 20),
      ],
    );
  });

  test('an instalment of a purchase in the book is not asked about, others '
      'by what the month takes', () {
    final whole = (day: DateTime.utc(2026, 12, 3), amount: 4999);
    final part = line(amount: 417, whole: whole);
    expect(ids(FakeBook(), [part]), ['b.0']);
    expect(
      ids(FakeBook([], [written('e', amount: 4999, day: 4)]), [part]),
      isEmpty,
    );
    expect(
      ids(FakeBook([], [written('e', amount: 417, day: 19)]), [part]),
      isEmpty,
    );
  });

  test('money given back, or not read, keeps its words, and so does a total '
      'that does not add up', () {
    final all = asked(FakeBook(), [
      line(amount: -60),
      line(amount: null),
    ], off: -1234);
    expect(
      [for (final c in all) (c.id, c.text, c.amount, c.at)],
      [
        ('b.0', '早餐店 -60', 0, sent),
        ('b.1', '早餐店 null', 0, sent),
        ('b.2', '帳單總額和讀到的明細差 1,234', 0, sent),
      ],
    );
    expect(asked(FakeBook(), const [], off: null), isEmpty);
  });

  test('how many were new and how many the book has is told (A56, G38)', () {
    BillFound? told;
    newOn(
      (lines: [line(), line(amount: 60, day: 21)], off: 0),
      FakeBook([], [written('e')]),
      source: (place) => CaptureSource('b.$place', 'cathayBill'),
      sent: sent,
      found: (found) => told = found,
    );
    expect(told, (fresh: 1, known: 1));
  });
}
