import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/book.dart';
import '../../../support/fuzz/search_fuzz.dart';

void main() {
  searchFuzz();

  test('P3 (review 50 4): a search reads the entries and what is typed '
      'alike: 臺 as 台, full-width as ASCII, no spaces', () {
    final book = Book(
      entries: [
        entry('a', amount: 120).withNote('臺北 午餐'),
        entry('b', amount: 80).withNote('Ｇoogle Play'),
      ],
    );
    List<String> found(String words) => [
      for (final e in book.searches.search(words)) e.id,
    ];
    for (final words in ['臺北', '台北', '臺北午餐', '台北 午餐']) {
      expect(found(words), ['a'], reason: words);
    }
    for (final words in ['google', 'ｇｏｏｇｌｅ', 'GOOGLEPLAY']) {
      expect(found(words), ['b'], reason: words);
    }
    // An amount typed with a full-width keyboard.
    expect(found('１２０'), ['a']);
    expect(found('120'), ['a']);
  });

  test('a group is led by its spending, the rest stand behind it', () {
    final paid = entry('paid', amount: 600, group: 'g');
    final forAmy = entry(
      'amy',
      type: EntryType.transfer,
      amount: 200,
      to: 'cash',
      group: 'g',
    );
    final alone = entry('alone');
    final book = Book(entries: [forAmy, paid, alone]);
    expect(book.queries.groupOf(forAmy).map((e) => e.id), ['paid', 'amy']);
    expect(book.queries.groupLead(forAmy).id, 'paid');
    expect(book.queries.isGroupTail(forAmy), isTrue);
    expect(book.queries.isGroupTail(paid), isFalse);
    expect(book.queries.groupOf(alone), [alone]);
  });

  test('a refund takes from what is left to refund', () {
    final bought = entry('bought', amount: 500);
    final book = Book(
      entries: [
        bought,
        entry('back', type: EntryType.income, amount: 120, refundOf: 'bought'),
      ],
    );
    expect(book.queries.refunded(bought), 120);
    expect(book.queries.refundable(bought), 380);
    // D79: the purchase a refund (or its draft) gives back.
    final back = book.entries.byId('back');
    expect(book.queries.originalOf(back), same(bought));
    expect(book.queries.originalOf(bought), isNull);
    expect(book.queries.originalOf(null), isNull);
  });

  test('a search finds words in any field, and an amount, newest first', () {
    final book = Book(
      entries: [
        entry('old', merchant: '便當店', date: DateTime.utc(2026, 9, 1)),
        entry('new', merchant: '便當店'),
        entry('tagged', tags: ['家用']),
        entry('priced', amount: 4321),
      ],
    );
    expect(book.searches.search('便當').map((e) => e.id), ['new', 'old']);
    expect(book.searches.search('家用').map((e) => e.id), ['tagged']);
    expect(book.searches.search('4321').map((e) => e.id), ['priced']);
    expect(book.searches.search('沒有'), isEmpty);
  });

  test('without amounts the words alone are looked in, also right after '
      'the same words found an amount', () {
    final book = Book(
      entries: [
        entry('priced', amount: 4321),
        entry('named', merchant: '4321 咖啡'),
      ],
    );
    List<String> found({required bool amounts}) => [
      for (final e in book.searches.search('4321', amounts: amounts)) e.id,
    ];
    expect(found(amounts: true), ['named', 'priced']);
    expect(found(amounts: false), ['named']);
    expect(found(amounts: true), ['named', 'priced']);
  });

  test('typing on narrows what was found; a change is searched afresh', () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: [Account('a', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: [
        entry('lunch', account: 'a', merchant: '午餐', amount: 120),
        entry('nap', account: 'a', merchant: '午睡', amount: 12),
        entry('dinner', account: 'a', merchant: '晚餐', amount: 1200),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final queries = ledger.searchService;
    List<String> found(String words) => [
      for (final e in queries.search(words)) e.id,
    ];
    expect(found('午'), ['nap', 'lunch']);
    // Longer words: among what 午 found.
    expect(found('午餐'), ['lunch']);
    // Words that could be an amount are matched whole, never narrowed:
    // 12 after 1 finds the entry of 12, which 1 found only in its text.
    expect(found('1'), isEmpty);
    expect(found('12'), ['nap']);
    expect(found('120'), ['lunch']);
    // A save: the month's text is worked out again, the rest kept.
    ledger.entryCommands.add(
      entry(
        'late',
        account: 'a',
        merchant: '午後',
        date: DateTime.utc(2026, 10, 4),
      ),
    );
    expect(found('午'), ['late', 'nap', 'lunch']);
    expect(found('午後'), ['late']);
  });

  test('spending made alike three times lately is usual', () {
    final alike = [
      for (var i = 0; i < 3; i++)
        entry(
          'm$i',
          merchant: '咖啡',
          date: day.subtract(Duration(days: i)),
        ),
    ];
    final book = Book(
      entries: [
        ...alike,
        entry('once', merchant: '書店'),
      ],
    );
    expect(book.queries.usual().map((e) => e.id), ['m0']);
    final twice = Book(entries: alike.sublist(1));
    expect(twice.queries.usual(), isEmpty);
  });

  test('merchants come most used first, with the category last used', () {
    final book = Book(
      entries: [
        entry(
          'a',
          merchant: '捷運',
          category: '交通',
          date: DateTime.utc(2026, 9, 1),
        ),
        entry('b', merchant: '捷運', category: '通勤'),
        entry('c', merchant: '咖啡'),
      ],
    );
    expect(book.names.merchantPicks, ['捷運', '咖啡']);
    expect(book.names.categoryAt('捷運'), '通勤');
    expect(book.names.categoryAt('沒去過'), isNull);
  });

  group('a 預定 entry is not recent nor the latest (D71)', () {
    // Today is 10/4; 10/6 and 10/8 are 預定.
    final soon = DateTime.utc(2026, 10, 6);
    final later = DateTime.utc(2026, 10, 8);

    test('usual spending and transfers leave it out', () {
      final book = Book(
        entries: [
          for (var i = 0; i < 2; i++)
            entry(
              'm$i',
              merchant: '咖啡',
              date: day.subtract(Duration(days: i)),
            ),
          entry('p', merchant: '咖啡', date: soon),
          entry('t0', type: EntryType.transfer, to: 'cash', amount: 500),
          entry(
            't1',
            type: EntryType.transfer,
            to: 'cash',
            amount: 500,
            date: later,
          ),
        ],
      );
      // Two alike by today, not three: not usual yet.
      expect(book.queries.usual(), isEmpty);
      // One transfer by today, not two.
      expect(book.queries.usualTransfers(), isEmpty);
      book.today = later;
      // On 10/8 three spendings alike, the latest 10/6's; two transfers.
      expect(book.queries.usual().map((e) => e.id), ['p']);
      expect(book.queries.usualTransfers().map((e) => e.id), ['t1']);
    });

    test('the last day an account was used counts either side, not 預定 '
        'ones', () {
      final book = Book(
        entries: [
          entry('a', date: DateTime.utc(2026, 9, 30)),
          entry('b', type: EntryType.transfer, to: 'cash', amount: 500),
          entry('c', account: 'card', date: soon),
        ],
      );
      // 'b' is of the bank on 10/4 and moves money to cash; the card's
      // only entry is 預定 on 10/6.
      expect(book.queries.lastUsedOn, {
        'bank': DateTime.utc(2026, 10, 4),
        'cash': DateTime.utc(2026, 10, 4),
      });
      expect(
        identical(book.queries.lastUsedOn, book.queries.lastUsedOn),
        isTrue,
      );
      book.today = soon;
      expect(book.queries.lastUsedOn['card'], DateTime.utc(2026, 10, 6));
    });

    test('the last used category comes from what counts today', () {
      final book = Book(
        entries: [
          entry('a', merchant: '捷運', category: '交通'),
          entry('b', merchant: '捷運', category: '通勤', date: soon),
          entry('c', merchant: '書店', date: later),
        ],
      );
      expect(book.names.lastAt('捷運')?.id, 'a');
      expect(book.names.categoryAt('捷運'), '交通');
      // 書店 is known, to pick, though used only on a 預定 entry: last.
      expect(book.names.merchantPicks, ['捷運', '書店']);
      book.today = soon;
      expect(book.names.categoryAt('捷運'), '通勤');
    });
  });

  test("a stock's trades come newest first", () {
    final book = Book(
      entries: [
        Entry(
          id: 'b1',
          date: DateTime.utc(2026, 9, 1),
          type: EntryType.buy,
          amount: 1000,
          account: 'bank',
          holding: '2330',
          shares: 1,
        ),
        Entry(
          id: 'b2',
          date: DateTime.utc(2026, 9, 9),
          type: EntryType.buy,
          amount: 1000,
          account: 'bank',
          holding: '2330',
          shares: 1,
        ),
        Entry(
          id: 'x',
          date: day,
          type: EntryType.buy,
          amount: 1,
          account: 'bank',
          holding: '0050',
          shares: 1,
        ),
      ],
    );
    expect(book.queries.tradesOf('2330').map((e) => e.id), ['b2', 'b1']);
    // In the book's order, as a replay breaks a day's ties; kept.
    final kept = book.queries.tradesInBookOrder('2330');
    expect(kept.map((e) => e.id), ['b1', 'b2']);
    expect(book.queries.tradesInBookOrder('2330'), same(kept));
    expect(book.queries.tradesInBookOrder('0050').map((e) => e.id), ['x']);
  });
  test('PRF-03: the search text worked out ahead, between frames, finds '
      'what a search finds; a change made meanwhile is searched afresh; '
      'told to stop, it stops', () async {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: [Account('a', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: [
        for (var i = 0; i < 3000; i++)
          entry(
            'e$i',
            account: 'a',
            date: DateTime.utc(2026, 10 - i % 9, 1 + i % 28),
            merchant: i.isEven ? '午餐$i' : '晚餐$i',
            amount: 100 + i,
          ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final queries = ledger.searchService;
    var asked = 0;
    // A slice of no time: a pause before every entry.
    await queries.prepareSearch(slice: Duration.zero, () async {
      asked++;
      if (asked == 2) {
        // A save while it works: a month's list made anew.
        ledger.entryCommands.add(
          entry(
            'late',
            account: 'a',
            date: DateTime.utc(2026, 10, 2),
            merchant: '午餐 late',
          ),
        );
      }
      return true;
    });
    expect(asked, 3001);
    final lunch = queries.search('午');
    expect(lunch, hasLength(1501));
    expect(lunch.map((e) => e.id), contains('late'));
    expect(queries.search('晚餐2999').map((e) => e.id), ['e2999']);

    // Told to stop at once: nothing worked out, and a search still finds.
    var stops = 0;
    await ledger.searchService.prepareSearch(() async {
      stops++;
      return false;
    });
    expect(stops, 1);
  });

  test('R138-6: whether an account has trades, a planned one too', () {
    Entry trade(String id, String account, DateTime date) => Entry(
      id: id,
      date: date,
      type: EntryType.buy,
      amount: 1000,
      account: account,
      category: '',
      holding: '2330',
      shares: 10,
    );
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 0),
        Account('broker', '券商', AccountKind.bank, 0),
        Account('later', '交割', AccountKind.bank, 0),
      ],
      categories: const [],
      entries: [
        trade('t1', 'broker', DateTime.utc(2026, 10, 2)),
        // 預定: a day still to come.
        trade('t2', 'later', DateTime.utc(2026, 11, 2)),
        entry('lunch', account: 'bank', date: DateTime.utc(2026, 10, 3)),
      ],
      holdings: const [
        Holding('2330', '台積電', shares: 0, price: 100, cost: 0, change: 0),
      ],
      budgets: const [],
      recurring: const [],
    );
    final queries = ledger.entryQueryService;
    expect(queries.tradesOn('broker'), isTrue);
    expect(queries.tradesOn('later'), isTrue);
    expect(queries.tradesOn('bank'), isFalse);
  });

  // Review 146 LOW-6: read from the stocks' index, a trade with no stock
  // code, as an old file or an import may hold, was missed, and the
  // account's editor let its kind change under it.
  test('review 146 LOW-6: a trade with no stock code still says the '
      'account trades', () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 0),
        Account('broker', '券商', AccountKind.bank, 0),
      ],
      categories: const [],
      entries: [
        Entry(
          id: 'old',
          date: DateTime.utc(2020, 3, 2),
          type: EntryType.dividend,
          amount: 1000,
          account: 'broker',
          category: '',
        ),
        entry('lunch', account: 'bank', date: DateTime.utc(2026, 10, 3)),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    final queries = ledger.entryQueryService;
    expect(queries.tradesOn('broker'), isTrue);
    expect(queries.tradesOn('bank'), isFalse);
    expect(queries.tradesOn('none'), isFalse);
  });
}

extension on Entry {
  /// This entry with [note].
  Entry withNote(String note) => Entry(
    id: id,
    date: date,
    type: type,
    amount: amount,
    account: account,
    category: category,
    note: note,
  );
}
