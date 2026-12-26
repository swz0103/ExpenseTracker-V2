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

    test('waits already, told by another reader too far apart to be one, or '
        'by a number no card has yet: once for each', () {
      List<String> like(List<Capture> waiting) => [
        for (final d in draftsOf(FakeBook(waiting)..endsIn('other', '9')))
          if (d.like) d.capture.id,
      ];
      Capture mail(
        String id, {
        String? lastFour = '1234',
        int amount = 75,
        int day = 20,
      }) => captureOf(
        id,
        from: 'mail',
        at: DateTime.utc(2026, 12, day, 9),
        lastFour: lastFour,
        amount: amount,
      );
      expect(like([captureOf('a'), mail('m')]), ['m']);
      // The one on no card known is the one marked, whichever is later.
      expect(like([captureOf('a', lastFour: '0'), mail('m')]), ['a']);
      expect(like([captureOf('a'), captureOf('b'), mail('m')]), ['m']);
      expect(like([captureOf('a'), mail('m', lastFour: '9')]), isEmpty);
      expect(like([captureOf('a'), mail('m', amount: 76)]), isEmpty);
      expect(like([captureOf('a'), mail('m', day: 21)]), isEmpty);
      // The notice stands for one of the two mails, not for both.
      expect(like([captureOf('a'), mail('m'), mail('n')]), ['m']);
      expect(like([captureOf('a'), captureOf('b')]), isEmpty);
    });
  });

  group('an e-invoice', () {
    test('is on what paid the last, or is said to pay, with its note', () {
      final book = FakeBook([invoiced('i')]);
      expect(only(book).ready, isFalse);
      expect(only(book).entry.account, isEmpty);
      book.lastPayer = 'cash';
      final draft = only(book);
      expect((draft.ready, draft.card?.name), (true, '現金'));
      final entry = draft.entry;
      expect((entry.account, entry.mark), ('cash', EntryMark.invoice));
      expect((entry.note, entry.category), ('拿鐵 發票 AB12345678', '飲食'));
      expect(entry.date, DateTime.utc(2026, 12, 20));
      final said = draftsOf(book, payer: 'other').single;
      expect((said.card?.id, said.entry.account), ('other', 'other'));
      // One no longer in use pays nothing.
      expect(draftsOf(book, payer: 'gone').single.ready, isFalse);
    });

    test('pays nothing a bank told of', () {
      final book = FakeBook([captureOf('a', lastFour: '9999')])
        ..lastPayer = 'cash';
      expect(only(book).card, isNull);
      expect(only(book).entry.mark, isNull);
    });

    List<(String, bool)> likes(FakeBook book) => [
      for (final d in draftsOf(book)) (d.capture.id, d.like),
    ];

    test('the bank told of too, waiting or booked, seems to be in the book; '
        'each stands for one', () {
      expect(likes(FakeBook([captureOf('a'), invoiced('i'), invoiced('j')])), [
        ('a', false),
        ('i', true),
        ('j', false),
      ]);
      final book = FakeBook(
        [captureOf('a', state: CaptureState.booked), invoiced('i')],
        [written('capture-a', account: 'cube')],
      );
      expect(likes(book), [('i', true)]);
      expect(likes(FakeBook([captureOf('a', amount: 76), invoiced('i')])), [
        ('a', false),
        ('i', false),
      ]);
    });

    test('another day it is another purchase', () {
      final book = FakeBook([captureOf('a'), invoiced('i', day: 19)]);
      expect(likes(book), [('a', false), ('i', false)]);
    });

    test('one booked before is another purchase, but the bank telling of it '
        'is not', () {
      final entries = [written('capture-i')];
      final before = invoiced('i', state: CaptureState.booked);
      expect(likes(FakeBook([before, invoiced('j')], entries)), [('j', false)]);
      expect(likes(FakeBook([before, captureOf('a')], entries)), [('a', true)]);
    });

    test('written by hand, the entry is both the bank\'s and its', () {
      final book = FakeBook([captureOf('a'), invoiced('i')], [written('e')]);
      expect(likes(book), [('a', true), ('i', true)]);
    });

    test('that entry, the bank and one invoice are one purchase: a second '
        'invoice is another', () {
      // At midnight, too, when the bank's comes no earlier than they do.
      for (final hour in [16, 0]) {
        final bank = captureOf('z', at: DateTime.utc(2026, 12, 20, hour));
        final book = FakeBook([invoiced('i'), invoiced('j'), bank]);
        expect(likes(book).where((l) => l.$2).map((l) => l.$1), ['i']);
        book.entries = [written('e')];
        final like = {
          for (final (id, like) in likes(book))
            if (like) id,
        };
        expect(like, {'z', 'i'}, reason: '$hour');
        book.entries = [written('e'), written('f')];
        expect(likes(book).map((l) => l.$2), everyElement(isTrue));
      }
    });

    test('at a shop not known is guessed by what was bought', () {
      final book = FakeBook([
        captureOf('i', merchant: '某店', invoice: '餐盒 發票 AB12345678'),
      ]);
      expect(only(book).entry.category, '飲食');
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
