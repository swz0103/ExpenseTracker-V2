import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/fake_book.dart';

/// Which purchases leave nothing to ask before they are booked.
void main() {
  const booked = CaptureState.booked;
  DateTime onDay(int day) => DateTime.utc(2026, 12, day, 8);
  List<String> sure(FakeBook book, [Set<String> heard = const {'a', 'b'}]) => [
    for (final draft in sureOf(book, heard)) draft.capture.id,
  ];

  test('on a card and at a shop the book knows, it is sure', () {
    final book = FakeBook([captureOf('a')]);
    expect(sure(book), ['a']);
    final entry = sureOf(book, {'a'}).single.entry;
    expect((entry.account, entry.category), ('cube', '飲食'));
  });

  test('only what was just heard of: what waits stays for the person', () {
    final book = FakeBook([captureOf('a'), captureOf('b', amount: 1200)]);
    expect(sure(book, {'b'}), ['b']);
    expect(sure(book, const {}), isEmpty);
  });

  test('a card, a shop or a message not known is asked about', () {
    for (final (name, capture) in [
      ('a card', captureOf('a', lastFour: '9999')),
      ('no card', captureOf('a', lastFour: null)),
      ('a new shop', captureOf('a', merchant: '書店')),
      ('no shop', captureOf('a', merchant: '', kind: '餐飲')),
      ('not read', captureOf('a', amount: 0, merchant: '', text: '原文')),
    ]) {
      expect(sure(FakeBook([capture])), isEmpty, reason: name);
    }
  });

  test('a trade in shares is asked about, whatever the book knows of it', () {
    final book = FakeBook(
      [tradedOf('a', code: '9901')],
      [tradeWritten('held', day: 1)],
    );
    expect(tradesIn(book, codeOf: (_) => '9901').single.ticked, isTrue);
    expect(sure(book), isEmpty);
  });

  test("one in a mail that may not be the bank's is asked about", () {
    expect(sure(FakeBook([captureOf('a', unverified: true)])), isEmpty);
  });

  test('one the book may have, written by hand up to three days off, is '
      'asked about', () {
    // The purchase is of the 20th.
    for (final (day, asked) in [
      (16, false),
      (17, true),
      (20, true),
      (23, true),
      (24, false),
    ]) {
      final book = FakeBook([captureOf('a')], [written('e', day: day)]);
      expect(sure(book), asked ? isEmpty : ['a'], reason: '$day');
    }
  });

  test('one written stands for each like it: two are both asked about', () {
    final book = FakeBook([captureOf('a'), captureOf('b')], [written('e')]);
    expect(sure(book), isEmpty);
  });

  test('another amount, another card or a purchase booked from here is not '
      'it', () {
    final book = FakeBook(
      [captureOf('a')],
      [
        written('more', amount: 76),
        written('other', account: 'other'),
        written('capture-z', account: 'cube'),
      ],
    )..endsIn('other', '5678');
    expect(sure(book), ['a']);
  });

  test('what something repeating takes from that card is asked about', () {
    expect(sure(FakeBook([captureOf('a')])..repeating = (75, 'cube')), isEmpty);
    expect(sure(FakeBook([captureOf('a')])..repeating = (75, 'other')), ['a']);
  });

  test('an e-invoice never says what paid it, so it is asked about', () {
    final book = FakeBook([invoiced('a')])..lastPayer = 'cash';
    expect(draftsOf(book).single.ready, isTrue);
    expect(sure(book), isEmpty);
  });

  test('a line of a bill, told of by nothing on the day, is asked about', () {
    expect(sure(FakeBook([captureOf('a', from: 'cathayMail')])), ['a']);
    expect(sure(FakeBook([captureOf('a', from: 'cathayBill')])), isEmpty);
  });

  test('one the bank told of some other way, too far apart to be taken for '
      'the same, is asked about', () {
    for (final (name, other, asked) in [
      ('its mail', captureOf('z', from: 'mail'), true),
      ('three days on', captureOf('z', from: 'mail', at: onDay(23)), true),
      ('four days on', captureOf('z', from: 'mail', at: onDay(24)), false),
      ('booked', captureOf('z', from: 'mail', state: booked), true),
      ('two rides', captureOf('z', at: onDay(20)), false),
      ('another sum', captureOf('z', from: 'mail', amount: 76), false),
      ('another card', captureOf('z', from: 'mail', lastFour: '9'), false),
      (
        "the card's on a phone",
        captureOf('z', from: 'mail', lastFour: '5'),
        true,
      ),
      ('a card not known', captureOf('z', from: 'mail', lastFour: '0'), true),
      ('its e-invoice', invoiced('z', day: 22), true),
    ]) {
      final book = FakeBook([captureOf('a'), other])
        ..endsIn('cube', '5')
        ..endsIn('other', '9');
      expect(sure(book, {'a'}), asked ? isEmpty : ['a'], reason: name);
    }
  });
}
