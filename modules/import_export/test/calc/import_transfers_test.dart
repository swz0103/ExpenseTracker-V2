import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';

import '../support/fake_book.dart';

// What a transfer carries besides its two accounts, written out and read
// back: the loan period a repayment pays (還款期數), the sums a payback
// settles (抵銷對象) and what its fee is spending under (手續費分類).

final _accounts = [
  Account('cash', '現金', AccountKind.cash, 0),
  Account('loan', '房貸', AccountKind.loan, 0),
  Account('friend', '代墊款', AccountKind.receivable, 0),
];

final _categories = [
  Category('飲食日常', 'food', 1),
  Category(interestCategory, 'loan', 1),
  Category('手續費', 'fee', 1),
  Category(feeCategory, 'other', 1),
  Category(otherIncomeCategory, 'income', 1, income: true),
];

FakeBook _book({List<Entry>? entries, Set<String> trashed = const {}}) =>
    FakeBook(
      accounts: _accounts,
      categories: _categories,
      entries: entries,
      trashed: trashed,
    );

Entry _moved(
  String id,
  String from,
  String to, {
  int day = 3,
  int amount = 500,
  int fee = 0,
  String? feeAs,
  int? period,
  List<String> settles = const [],
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.transfer,
  amount: amount,
  account: from,
  to: to,
  category: transferCategory,
  fee: fee,
  feeAs: feeAs,
  loanPeriod: period,
  settles: settles,
);

String _export(List<Entry> entries) => toCsv(_book().account, entries);

Import _read(FakeBook book, String text) =>
    importCsv(book, text, fallback: 'cash');

List<String> _header(String text) =>
    text.split('\r\n').first.replaceFirst('\u{FEFF}', '').split(',');

void main() {
  group('a loan\'s repayment', () {
    test('keeps the period it pays, and its interest', () {
      final found = _read(
        _book(),
        _export([
          _moved('a', 'cash', 'loan', fee: 80, feeAs: interestCategory),
          _moved('b', 'cash', 'loan', day: 4, period: 9, feeAs: '利息'),
          _moved('c', 'cash', 'loan', day: 5),
        ]),
      );
      expect(found.problems, isEmpty);
      expect(
        [for (final e in found.entries) (e.loanPeriod, e.fee, e.feeAs)],
        [(null, 80, '利息'), (9, 0, '利息'), (null, 0, null)],
      );
    });

    test('whose fee was under no category of its own does not turn it into '
        'interest', () {
      final text = _export([_moved('a', 'cash', 'loan', fee: 15)]);
      expect(text, contains(feeCategory));
      final found = _read(_book(), text);
      expect(
        (found.entries.single.fee, found.entries.single.feeAs),
        (15, null),
      );
      expect(found.categories, isEmpty);
    });

    test('says so when its period cannot be read, and one of no loan keeps '
        'none', () {
      final found = _read(
        _book(),
        '日期,類型,金額,帳戶,轉入帳戶,還款期數\n'
        '2026-10-03,轉帳,500,現金,房貸,第三期\n'
        '2026-10-04,轉帳,500,現金,代墊款,3\n'
        '2026-10-05,轉帳,500,現金,房貸,0\n',
      );
      expect(found.problems, ['第 2 行：還款期數看不懂']);
      expect([for (final e in found.entries) e.loanPeriod], [null, null]);
    });
  });

  group('a payback', () {
    final lent = _moved('l1', 'cash', 'friend', day: 1, amount: 300);
    final later = _moved('l2', 'cash', 'friend', day: 2);

    test('still settles the sums it was ticked against', () {
      final back = _moved('b', 'friend', 'cash', settles: ['l2', 'opening']);
      final found = _read(_book(), _export([lent, later, back]));
      expect(found.entries.last.settles, ['l2', 'opening']);
    });

    test('names them by the ids they take here: a new one for one in '
        '最近刪除, the book\'s own for one it has', () {
      final back = _moved('b', 'friend', 'cash', settles: ['l1', 'l2']);
      final text = _export([lent, later, back]);
      final renewed = _read(_book(trashed: {'l2'}), text);
      final ids = [for (final e in renewed.entries) e.id];
      expect(ids[1], isNot('l2'));
      expect(renewed.entries.last.settles, ['l1', ids[1]]);

      // The book has the first under an id of its own.
      final held = _read(
        _book(entries: [_moved('own', 'cash', 'friend', day: 1, amount: 300)]),
        text,
      );
      expect([for (final e in held.entries) e.id], ['l2', 'b']);
      expect(held.entries.last.settles, ['own', 'l2']);
    });

    test('is read the same whatever order the lines come in, and keeps a sum '
        'the file does not hold, as one of a year before', () {
      final found = _read(
        _book(trashed: {'l2'}),
        '日期,類型,金額,帳戶,轉入帳戶,編號,抵銷對象\n'
        '2026-10-03,轉帳,500,代墊款,現金,b,l2、gone\n'
        '2026-10-02,轉帳,500,現金,代墊款,l2,\n',
      );
      expect([for (final e in found.entries) e.id], ['n0', 'b']);
      expect(found.entries.last.settles, ['n0', 'gone']);
    });

    test('never keeps what could be no id of a book', () {
      final found = _read(
        _book(),
        '日期,類型,金額,帳戶,轉入帳戶,編號,抵銷對象\n'
        '2026-10-03,轉帳,500,代墊款,現金,b,a:b/../z、opening:friend\n',
      );
      expect(found.entries.single.settles, [TransferDrafts.openingSettled]);
    });
  });

  test('a fee under a category the book lacks adds it', () {
    final found = _read(
      _book(),
      '日期,類型,金額,帳戶,轉入帳戶,手續費,手續費分類\n'
      '2026-10-03,轉帳,500,現金,代墊款,15,跨行費\n'
      '2026-10-04,轉帳,500,現金,代墊款,15,\n',
    );
    expect([for (final e in found.entries) e.feeAs], ['跨行費', null]);
    expect([for (final c in found.categories) c.name], ['跨行費']);
  });

  test('a file of a version before reads as it did: interest into a loan, no '
      'period, the oldest sum settled first', () {
    final found = _read(
      _book(),
      '日期,類型,金額,帳戶,轉入帳戶,手續費,編號\n'
      '2026-10-03,轉帳,500,現金,房貸,80,a\n'
      '2026-10-04,轉帳,500,代墊款,現金,,b\n',
    );
    expect(found.problems, isEmpty);
    expect(
      [
        for (final e in found.entries)
          (e.feeAs, e.loanPeriod, e.settles.isEmpty),
      ],
      [('利息', null, true), (null, null, true)],
    );
  });

  test('a file with none of these has no column for them', () {
    final plain = _export([_moved('a', 'cash', 'friend', fee: 15)]);
    expect(_header(plain).last, '轉入帳戶編號');
    final said = _export([
      _moved('a', 'cash', 'friend', fee: 15, feeAs: '手續費'),
    ]);
    expect(_header(said).last, '手續費分類');
  });
}
