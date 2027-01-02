import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/fake_book.dart';

/// What the trades in shares that wait would be booked as, and which of
/// them the book has already.
void main() {
  const booked = CaptureState.booked;
  const ignored = CaptureState.ignored;

  List<TradeDraft> drafts(
    FakeBook book, {
    String? account,
    Map<String, bool> byHand = const {},
  }) => tradesIn(
    book,
    codeOf: book.trades.codeOf,
    account: account,
    byHand: byHand,
  );

  List<String> ticked(FakeBook book, {Map<String, bool> byHand = const {}}) => [
    for (final d in drafts(book, byHand: byHand))
      if (d.ticked) d.capture.id,
  ];

  test('each keeps the price its statement writes, where what it came to '
      'does not tell it', () {
    final book = FakeBook(
      [
        // 3 at 96.35 come to 289.05, cut to the dollar.
        tradedOf('m.0', shares: 3, price: 96.35, amount: 289),
        tradedOf('m.1', sell: true, shares: 3, price: 96.35, amount: 289),
        tradedOf('m.2', shares: 3, price: null, amount: 289),
      ],
      [tradeWritten('held', day: 1)],
    );
    expect([for (final d in drafts(book)) d.entry.price], [96.35, 96.35, null]);
  });

  test('a buy and a sale are entries of their day, with the fee and the tax '
      'of the statement', () {
    final book = FakeBook(
      [
        tradedOf('m.0'),
        tradedOf('m.1', sell: true, shares: 30, amount: 1203, fee: 1, tax: 3),
      ],
      [tradeWritten('held', day: 1)],
    );
    final [buy, sale] = drafts(book);
    final Entry entry = buy.entry;
    expect(
      (entry.id, entry.type, entry.date),
      ('capture-m.0', EntryType.buy, DateTime.utc(2026, 12, 18)),
    );
    expect(
      (entry.holding, entry.shares, entry.amount, entry.fee, entry.tax),
      ('9901', 1000, 50050, 20, 0),
    );
    expect((entry.account, entry.category), ('bank', investmentCategory));
    expect((entry.merchant, entry.note), ('', ''));
    expect(
      (sale.entry.type, sale.entry.fee, sale.entry.tax),
      (EntryType.sell, 1, 3),
    );
    expect(
      [
        for (final d in [buy, sale]) d.ticked,
      ],
      [true, true],
    );
  });

  test('the trades are none of the purchases, which are as they were', () {
    final book = FakeBook([captureOf('a'), tradedOf('m.0')]);
    expect([for (final d in draftsOf(book)) d.capture.id], ['a']);
    expect([for (final d in drafts(book)) d.capture.id], ['m.0']);
    expect(drafts(FakeBook([captureOf('a')])), isEmpty);
  });

  test('each is on the account of the last, or the one picked; before any, '
      'none is ready', () {
    final book = FakeBook([tradedOf('m.0')]);
    expect(drafts(book).single.account?.id, 'bank');
    expect(drafts(book, account: 'cash').single.entry.account, 'cash');
    book.trades.lastAccount = null;
    final draft = drafts(book).single;
    expect((draft.account, draft.ready, draft.ticked), (null, false, false));
    // One ticked before an account is chosen waits for one all the same.
    expect(ticked(book, byHand: {'m.0': true}), isEmpty);
  });

  test('a stock is known by its code, or its name; else it is asked', () {
    final book = FakeBook([
      tradedOf('m.0', name: '沒聽過', code: '9902'),
      tradedOf('m.1', name: '沒聽過的'),
    ]);
    final [said, asked] = drafts(book);
    expect((said.code, said.ticked), ('9902', true));
    expect((asked.code, asked.ready, asked.ticked), (null, false, false));
  });

  test('one that may not be from the broker, or whose figures do not agree, '
      'is for the person to tick', () {
    final book = FakeBook([
      tradedOf('m.0', unverified: true),
      tradedOf('n.0', day: 17, agrees: false),
    ]);
    expect([for (final d in drafts(book)) d.ready], [true, true]);
    expect(ticked(book), isEmpty);
    expect(ticked(book, byHand: {'m.0': true}), ['m.0']);
  });

  group('one the book has', () {
    bool known(Entry entry, [Capture? capture]) =>
        drafts(FakeBook([capture ?? tradedOf('m.0')], [entry])).single.known;

    test('on any account is marked and not ticked', () {
      for (final account in ['bank', 'cash', pastInvestmentsId]) {
        final book = FakeBook(
          [tradedOf('m.0')],
          [tradeWritten('w', account: account)],
        );
        expect(drafts(book).single.known, isTrue, reason: account);
        expect(ticked(book), isEmpty, reason: account);
        expect(ticked(book, byHand: {'m.0': true}), ['m.0'], reason: account);
      }
    });

    test('is of that day, way and shares, for about that much', () {
      expect(known(tradeWritten('w', amount: 50070)), isTrue);
      expect(known(tradeWritten('w', amount: 51000)), isFalse);
      expect(known(tradeWritten('w', day: 17)), isFalse);
      expect(known(tradeWritten('w', shares: 999)), isFalse);
      expect(known(tradeWritten('w', type: EntryType.sell)), isFalse);
      expect(known(tradeWritten('w', holding: '9902')), isFalse);
    });

    test('stands for one trade, not for every one like it', () {
      final book = FakeBook(
        [tradedOf('m.0'), tradedOf('m.1')],
        [tradeWritten('w')],
      );
      expect([for (final d in drafts(book)) d.known], [true, false]);
      expect(ticked(book), ['m.1']);
    });

    test('booked from the same mail is another of its trades', () {
      final book = FakeBook(
        [tradedOf('m.0', state: booked), tradedOf('m.1')],
        [tradeWritten('capture-m.0')],
      );
      expect(ticked(book), ['m.1']);
    });
  });

  group('a statement in two mails', () {
    test('is asked about once', () {
      final book = FakeBook([
        tradedOf('m.0'),
        tradedOf('m.1'),
        tradedOf('n.0'),
        tradedOf('n.1'),
      ]);
      expect(
        [for (final d in drafts(book)) d.twice],
        [false, false, true, true],
      );
      expect(ticked(book), ['m.0', 'm.1']);
    });

    test('with one more trade in the other has that one left', () {
      final book = FakeBook([
        tradedOf('m.0'),
        tradedOf('n.0'),
        tradedOf('n.1'),
      ]);
      expect(ticked(book), ['m.0', 'n.1']);
    });

    test('is done with once the first was, booked or left out', () {
      final again = FakeBook(
        [tradedOf('m.0', state: booked), tradedOf('n.0')],
        [tradeWritten('capture-m.0')],
      );
      expect(drafts(again).single.known, isTrue);
      expect(ticked(again), isEmpty);
      final left = FakeBook([tradedOf('m.0', state: ignored), tradedOf('n.0')]);
      expect(drafts(left).single.twice, isTrue);
      expect(ticked(left), isEmpty);
    });

    test('of which one may not be the broker\'s leaves the other as it is', () {
      for (final state in [CaptureState.waiting, ignored]) {
        final book = FakeBook([
          tradedOf('m.0', unverified: true, state: state),
          tradedOf('n.0'),
        ]);
        expect(ticked(book), ['n.0'], reason: state.name);
      }
      final after = FakeBook([
        tradedOf('m.0'),
        tradedOf('n.0', unverified: true),
      ]);
      expect([for (final d in drafts(after)) d.twice], [false, true]);
    });
  });

  group('a sale', () {
    test('of more than is held is not ready, and the others beside it are', () {
      final book = FakeBook([
        tradedOf('m.0', sell: true, shares: 2000, amount: 100100),
        tradedOf('m.1', name: '別檔', code: '9902'),
      ]);
      final [sale, buy] = drafts(book, byHand: {'m.0': true});
      expect((sale.beyond, sale.ready, sale.ticked), (true, false, false));
      expect((buy.beyond, buy.ticked), (false, true));
    });

    test('of what is bought before it stands on that being booked', () {
      final book = FakeBook([
        tradedOf('m.0', day: 17),
        tradedOf('n.0', sell: true),
      ]);
      expect(ticked(book), ['m.0', 'n.0']);
      final [_, sale] = drafts(book, byHand: {'m.0': false});
      expect((sale.beyond, sale.ticked), (true, false));
    });

    test('that closes a position of its day comes after what it closes', () {
      final book = FakeBook([
        tradedOf('m.0', sell: true, dayTrade: true),
        tradedOf('m.1'),
      ]);
      expect(ticked(book), ['m.1', 'm.0']);
      final sale = drafts(book).last;
      expect((sale.entry.dayTrade, sale.beyond), (true, false));
    });
  });

  test('they are in turn by day and place, and told the latest day first', () {
    final book = FakeBook([
      for (var i = 0; i < 12; i++) tradedOf('m.$i', shares: i + 1),
      tradedOf('n.0', day: 17),
    ]);
    expect(
      [for (final d in drafts(book)) d.capture.id],
      ['n.0', for (var i = 0; i < 12; i++) 'm.$i'],
    );
    expect(
      [for (final d in latestFirst(drafts(book))) d.capture.id],
      [for (var i = 0; i < 12; i++) 'm.$i', 'n.0'],
    );
  });
}
