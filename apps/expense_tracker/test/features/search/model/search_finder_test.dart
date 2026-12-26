import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/features/search/model/search_finder.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/book.dart';

/// 搜尋's finder over a small book: each kind by the rule its own page
/// finds by, and nothing told of an amount while amounts are hidden.
void main() {
  const gym = Recurring(
    id: 'gym',
    name: '健身房',
    amount: 1200,
    day: 5,
    account: 'bank',
    category: '健康',
    active: false,
  );
  const phone = Recurring(
    id: 'phone',
    name: '電話費',
    amount: 499,
    day: 8,
    account: 'bank',
    category: '健康',
    merchant: '臺灣大哥大',
  );

  Book bookOf() => Book(
    entries: [
      entry('tea', merchant: '茶湯會', amount: 65),
      entry('tea2', merchant: '茶湯會', amount: 60),
      entry('noodle', merchant: '臺南麵店', amount: 120),
      entry(
        'ahead',
        merchant: '臺中旅館',
        amount: 3000,
        date: DateTime.utc(2026, 12, 1),
      ),
      entry('trip', tags: ['臺東'], amount: 1200),
    ],
    recurring: const [gym, phone],
  );

  SearchFinder finderOf(Book book, {bool hidden = false}) => SearchFinder(
    records: (words, {required amounts}) => [
      for (final e in book.searches.search(words, amounts: amounts))
        (entry: e, merge: false),
    ],
    settings: (words) => [
      if ('外觀'.contains(words))
        (
          name: '外觀',
          page: '外觀與操作',
          route: AppRoutes.settingsPart(SettingsDestination.appearance),
        ),
    ],
    names: book.names,
    recurring: book.recurring,
    amountsHidden: () => hidden,
    costs: (words, item) =>
        book.searches.isAmount(words, item.amount, item.account),
  );

  List<String> ids(SearchFound found) => [
    for (final record in found.records) record.entry.id,
  ];

  test('the same words are looked for in every kind, 臺 read as 台', () {
    final found = finderOf(bookOf()).find(' 台 ');
    expect(found.words, '台');
    expect(ids(found), ['ahead', 'trip', 'noodle']);
    // One only on a 預定 entry comes last, with no visit yet.
    expect(found.merchants, [
      (name: '臺南麵店', visits: 1, spent: 120),
      (name: '臺中旅館', visits: 0, spent: 0),
    ]);
    expect(found.recurring, [phone], reason: 'by its merchant');
    expect(found.settings, isEmpty);
    expect(found.count(SearchKind.all), 6);
    expect(found.count(SearchKind.records), 3);
    expect(found.count(SearchKind.merchants), 2);
    expect(found.count(SearchKind.recurring), 1);
    expect(found.count(SearchKind.settings), 0);
  });

  test('a recurring item is found by its category too, those paused last', () {
    expect(finderOf(bookOf()).find('健康').recurring, [phone, gym]);
    expect(finderOf(bookOf()).find('健身').recurring, [gym]);
  });

  test('a setting is found by the settings\' own rule', () {
    final found = finderOf(bookOf()).find('外觀');
    expect(found.settings.single.name, '外觀');
    expect(found.count(SearchKind.all), 1);
  });

  test('nothing typed finds nothing, nor does what holds no letter', () {
    // A zero-width space would be in every name.
    for (final typed in ['', '  ', '\u200B']) {
      final found = finderOf(bookOf()).find(typed);
      expect(found.words, isEmpty);
      expect(found.count(SearchKind.all), 0);
    }
  });

  test('an amount finds its records, but not while amounts are hidden: '
      'one found would tell it', () {
    final open = finderOf(bookOf()).find('1200');
    expect(ids(open), ['trip']);
    expect(open.amountsLeftOut, isFalse);

    final book = bookOf();
    final hidden = finderOf(book, hidden: true);
    for (final typed in ['1200', '1,200', '-1200', '１２００']) {
      final found = hidden.find(typed);
      expect(found.count(SearchKind.all), 0, reason: typed);
      expect(found.amountsLeftOut, isTrue, reason: typed);
    }
    // Words are looked for as ever, and what an amount found before the
    // amounts were hidden is not shown again after.
    expect(ids(hidden.find('茶湯')), ['tea2', 'tea']);
    expect(hidden.find('茶湯').amountsLeftOut, isFalse);
    expect(ids(finderOf(book).find('65')), ['tea']);
    expect(ids(hidden.find('65')), isEmpty);
  });

  test('the example is the merchant visited most; none in a new book', () {
    expect(finderOf(bookOf()).example, '茶湯會');
    expect(finderOf(Book()).example, isNull);
  });

  test('a recurring item is found by its amount as a record is, but not '
      'while amounts are hidden (A56, G07)', () {
    final book = bookOf();
    final typed = '${gym.amount}';
    expect(
      [for (final r in finderOf(book).find(typed).recurring) r.id],
      [gym.id],
    );
    expect(finderOf(book, hidden: true).find(typed).recurring, isEmpty);
  });
}
