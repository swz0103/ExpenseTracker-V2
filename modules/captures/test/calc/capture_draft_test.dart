import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/fake_book.dart';

/// What each purchase waiting would be booked as.
void main() {
  CaptureDraft only(FakeBook book) => draftsOf(book).single;

  test('on the card its digits name, under the shop and its category', () {
    final draft = only(FakeBook([captureOf('a')]));
    final entry = draft.entry;
    expect(draft.card?.id, 'cube');
    expect(draft.ready, isTrue);
    expect(draft.like, isFalse);
    expect((entry.id, entry.account), ('capture-a', 'cube'));
    expect((entry.type, entry.amount), (EntryType.expense, 75));
    expect(entry.date, DateTime.utc(2026, 12, 20));
    expect((entry.merchant, entry.category), ('早餐店', '飲食'));
    expect(entry.note, isEmpty);
  });

  test('with no shop told, under the category the bank\'s word names', () {
    final entry = only(FakeBook([captureOf('a', merchant: '', kind: '餐飲')]))
        .entry;
    expect((entry.merchant, entry.category), ('', '飲食'));
  });

  test('on no card when none, or more than one, ends so', () {
    final book = FakeBook([captureOf('a', lastFour: '9999')]);
    expect(only(book).card, isNull);
    expect(only(book).ready, isFalse);
    expect(only(book).entry.account, isEmpty);
    final none = FakeBook([captureOf('a', lastFour: null)]);
    expect(only(none).card, isNull);
    final alike = FakeBook([captureOf('a')])..endsIn('other', '1234');
    expect(only(alike).card, isNull);
  });

  test('under what the person last made of the name', () {
    const told = 'GOOGLE*YOUTUBE MEMBER';
    final book = FakeBook([captureOf('a', merchant: told)]);
    final first = only(book).entry;
    expect((first.merchant, first.category), (told, '其他支出'));
    book.entries = [
      Entry(
        id: 'capture-old',
        date: DateTime.utc(2026, 11, 20),
        type: EntryType.expense,
        amount: 75,
        account: 'cube',
        category: '飲食',
        merchant: '早餐店',
      ),
    ];
    final again = FakeBook([
      captureOf('a', merchant: told),
      captureOf('old', merchant: told, state: CaptureState.booked),
    ], book.entries);
    expect(
      (only(again).entry.merchant, only(again).entry.category),
      ('早餐店', '飲食'),
    );
  });

  test('under the name told, once the last one of it has no shop', () {
    const told = 'GOOGLE*YOUTUBE MEMBER';
    final book = FakeBook(
      [
        captureOf('a', merchant: told),
        captureOf('old', merchant: told, state: CaptureState.booked),
      ],
      [
        Entry(
          id: 'capture-old',
          date: DateTime.utc(2026, 11, 20),
          type: EntryType.expense,
          amount: 75,
          account: 'cube',
          category: '飲食',
        ),
      ],
    );
    expect(only(book).entry.merchant, told);
  });

  group('one the book seems to have', () {
    test('is of the same day and amount, written by hand', () {
      bool like(Entry entry) => only(FakeBook([captureOf('a')], [entry])).like;
      expect(like(written('e')), isTrue);
      expect(like(written('e', account: 'other')), isTrue);
      expect(like(written('e', amount: 76)), isFalse);
      // One booked from another notice is that one's.
      expect(like(written('capture-z')), isFalse);
    });

    test('is not on a card known to end in other digits', () {
      final book = FakeBook([captureOf('a')], [written('e', account: 'other')])
        ..endsIn('other', '5678');
      expect(only(book).like, isFalse);
    });

    test('stands for one purchase, not for each like it', () {
      final book = FakeBook([captureOf('a'), captureOf('b')], [written('e')]);
      expect([for (final d in draftsOf(book)) d.like], [true, false]);
    });
  });

  test('one that could not be read keeps its message as the note', () {
    final draft = only(
      FakeBook(
        [captureOf('a', amount: 0, merchant: '', lastFour: null, text: '原文')],
        [written('e', amount: 0)],
      ),
    );
    expect(draft.ready, isFalse);
    expect(draft.like, isFalse);
    expect(draft.entry.note, '原文');
    // Nor with its card known: its amount is still to be typed.
    final carded = only(FakeBook([captureOf('a', amount: 0, text: '原文')]));
    expect(carded.card?.id, 'cube');
    expect(carded.ready, isFalse);
    expect(draft.entry.amount, 0);
  });
}
