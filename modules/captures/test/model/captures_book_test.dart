import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/fake_book.dart';

/// What the pages count on of the book they are given, held here of the
/// one the tests use (the app's own: test/app/ledger_captures_test.dart).
void main() {
  test('what is booked waits no more, and does again once taken back', () {
    final CapturesBook book = FakeBook([captureOf('a')]);
    final undo = book.book([draftsOf(book).single.entry]);
    expect(book.waiting, isEmpty);
    expect(book.entryOf(book.done.single)?.amount, 75);
    expect(book.canPutBack('a'), isFalse);
    expect(book.lastBookedAt('早餐店')?.id, 'capture-a');
    undo();
    expect(book.done, isEmpty);
    expect(book.waiting.single.state, CaptureState.waiting);
  });

  test('a card is known by the digits it is given', () {
    final CapturesBook book = FakeBook();
    final undo = book.endsIn('other', '5678');
    expect(book.cards.last.fours, ['5678']);
    undo!();
    expect(book.cards.last.fours, isEmpty);
  });

  test('a card can be told by any of its digits, or by none', () {
    const card = CaptureCard(id: 'c', name: '卡', fours: ['1234', '5678']);
    expect([null, '1234', '5678'].every(card.mayEndIn), isTrue);
    expect(card.mayEndIn('9999'), isFalse);
    expect(const CaptureCard(id: 'c', name: '卡').mayEndIn('9999'), isTrue);
  });
}
