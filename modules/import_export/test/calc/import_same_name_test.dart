import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

// Review 118: two accounts of one name and currency in a file, read into
// a book that has none of them by their ids, are two, never one; what
// is asked is asked once for each, all at once.

Entry _line(String id, int amount, String account, {String? to}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, 3),
  type: to == null ? EntryType.expense : EntryType.transfer,
  amount: amount,
  account: account,
  to: to,
  category: to == null ? '飲食日常' : '',
);

/// A book of two NT$ 現金, w1 and w2: 300 from w1, 500 from w2, and 70
/// from w2 into w1.
final _source = FakeBook(
  accounts: [
    Account('w1', '現金', AccountKind.cash, 0),
    Account('w2', '現金', AccountKind.cash, 0),
  ],
  entries: [
    _line('f1', 300, 'w1'),
    _line('f2', 500, 'w2'),
    _line('f3', 70, 'w2', to: 'w1'),
  ],
);

String get _file => toCsv(_source.account, _source.entries);

Import _import(FakeBook book, String text, [Map<AccountKey, String>? chosen]) =>
    importCsv(book, text, fallback: 'other', accounts: chosen ?? const {});

FakeBook _book(List<Account> accounts, {List<Entry>? entries}) => FakeBook(
  accounts: [Account('other', '錢包', AccountKind.cash, 0), ...accounts],
  entries: entries,
);

/// Each entry read, by its id: its account and, of a transfer, where to.
Map<String, (String, String?)> _booked(Import found) => {
  for (final e in found.entries) e.id: (e.account, e.to),
};

void main() {
  test('R118-1: a book of no 現金 gets two, the transfer between them', () {
    final found = _import(_book(const []), _file);
    expect(found.asking, isEmpty);
    expect(found.problems, isEmpty);
    expect(found.accounts, hasLength(2));
    final [one, two] = [for (final a in found.accounts) a.id];
    expect(one, isNot(two));
    expect(_booked(found), {
      'f1': (one, null),
      'f2': (two, null),
      'f3': (two, one),
    });
  });

  group('R118-2: the book has 現金 by other ids', () {
    test('two of the book: each of the file asked apart', () {
      final book = _book([
        Account('v1', '現金', AccountKind.cash, 0),
        Account('v2', '現金', AccountKind.cash, 0),
      ]);
      final asked = _import(book, _file);
      expect(asked.entries, isEmpty);
      expect(asked.asking, hasLength(2));
      final [first, second] = asked.asking;
      expect([first.key.fileId, second.key.fileId], ['w1', 'w2']);
      expect([first.several, second.several], [true, true]);
      expect([first.lines, second.lines], [2, 2]);
      expect([for (final a in first.among) a.id], ['v1', 'v2']);
      // Answered apart, each goes where the person said.
      final found = _import(book, _file, {first.key: 'v2', second.key: 'v1'});
      expect(found.asking, isEmpty);
      expect(found.problems, isEmpty);
      expect(_booked(found), {
        'f1': ('v2', null),
        'f2': ('v1', null),
        'f3': ('v1', 'v2'),
      });
    });

    test('one of the book: asked, never made one unsaid; or one added', () {
      final book = _book([Account('v1', '現金', AccountKind.cash, 0)]);
      final asked = _import(book, _file);
      expect(asked.entries, isEmpty);
      expect(asked.asking, hasLength(2));
      final [first, second] = asked.asking;
      expect([for (final a in first.among) a.id], ['v1']);
      final found = _import(book, _file, {
        first.key: 'v1',
        second.key: addAccountAnswer,
      });
      expect(found.asking, isEmpty);
      expect(found.problems, isEmpty);
      final added = found.accounts.single;
      expect((added.name, added.currency), ('現金', homeCode));
      expect(_booked(found), {
        'f1': ('v1', null),
        'f2': (added.id, null),
        'f3': (added.id, 'v1'),
      });
    });

    test('both said one account: the transfer said left out', () {
      final book = _book([Account('v1', '現金', AccountKind.cash, 0)]);
      final [first, second] = _import(book, _file).asking;
      final found = _import(book, _file, {first.key: 'v1', second.key: 'v1'});
      expect(_booked(found), {'f1': ('v1', null), 'f2': ('v1', null)});
      expect(found.problems.single, contains(importSameAccountWords('現金')));
    });

    test('one of the file and one of the book: it, unasked', () {
      final file = toCsv(_source.account, [_line('f1', 300, 'w1')]);
      final book = _book([Account('v1', '現金', AccountKind.cash, 0)]);
      final found = _import(book, file);
      expect(found.asking, isEmpty);
      expect(_booked(found), {'f1': ('v1', null)});
    });

    test('the book holding one of the file by its id: the other is not it', () {
      final book = _book([Account('w1', '現金', AccountKind.cash, 0)]);
      final found = _import(book, _file);
      expect(found.asking, isEmpty);
      final added = found.accounts.single.id;
      expect(_booked(found), {
        'f1': ('w1', null),
        'f2': (added, null),
        'f3': (added, 'w1'),
      });
    });
  });

  test('R118-3: lines the book holds by their 編號 ask nothing', () {
    // f1, of w2, was read before; only f2, of w1, is new.
    final file = toCsv(_source.account, [
      _line('f1', 300, 'w2'),
      _line('f2', 500, 'w1'),
    ]);
    final book = _book(
      [Account('v1', '現金', AccountKind.cash, 0)],
      entries: [_line('f1', 300, 'v1')],
    );
    final found = _import(book, file);
    expect(found.asking, isEmpty);
    // v1 is w2, as f1 says (review 121, R121-1): w1 is another, added.
    expect(_booked(found), {'f2': ('w1', null)});
    expect([for (final a in found.accounts) (a.id, a.name)], [('w1', '現金')]);
    // A file of names alone, all of it read before: nothing asked.
    final twice = _book(
      [
        Account('v1', '現金', AccountKind.cash, 0),
        Account('v2', '現金', AccountKind.cash, 0),
      ],
      entries: [_line('f1', 300, 'v1'), _line('f2', 500, 'v2')],
    );
    const names =
        '日期,類型,金額,帳戶,分類,編號\n'
        '2026-10-03,支出,300,現金,飲食日常,f1\n'
        '2026-10-03,支出,500,現金,飲食日常,f2\n';
    final again = _import(twice, names);
    expect(again.asking, isEmpty);
    expect(again.skipped, 2);
  });

  test('R118-4: a transfer between two names asked about asks both', () {
    final book = _book([
      Account('a1', '甲', AccountKind.cash, 0),
      Account('a2', '甲', AccountKind.cash, 0),
      Account('b1', '乙', AccountKind.cash, 0),
      Account('b2', '乙', AccountKind.cash, 0),
    ]);
    const file =
        '日期,類型,金額,帳戶,轉入帳戶\n'
        '2026-10-03,轉帳,70,甲,乙\n';
    final asked = _import(book, file);
    expect(
      [for (final q in asked.asking) (q.key.name, q.lines)],
      [('甲', 1), ('乙', 1)],
    );
    final found = _import(book, file, {
      asked.asking.first.key: 'a2',
      asked.asking.last.key: 'b1',
    });
    expect(_booked(found), {found.entries.single.id: ('a2', 'b1')});
  });

  test('R118-6: an amount of no code and one of NT\$ are one question', () {
    final book = _book([
      Account('v1', '現金', AccountKind.cash, 0),
      Account('v2', '現金', AccountKind.cash, 0),
    ]);
    const file =
        '日期,類型,金額,帳戶,分類\n'
        '2026-10-03,支出,300,現金,飲食日常\n'
        '2026-10-03,支出,$homeCode 500,現金,飲食日常\n';
    final asked = _import(book, file);
    expect(asked.asking.single.lines, 2);
    final found = _import(book, file, {asked.asking.single.key: 'v2'});
    expect([for (final e in found.entries) e.account], ['v2', 'v2']);
  });

  group('R118-7: a name of a NT\$ and a US\$ account, no code written', () {
    final book = _book([
      Account('a1', '國泰', AccountKind.bank, 0),
      Account('a2', '國泰', AccountKind.bank, 0, currency: 'USD'),
    ]);

    test('a file writing no code: which is asked', () {
      const file =
          '日期,類型,金額,帳戶,分類\n'
          '2026-10-03,支出,300,國泰,飲食日常\n';
      final asked = _import(book, file);
      expect([for (final a in asked.asking.single.among) a.id], ['a1', 'a2']);
      expect(asked.entries, isEmpty);
    });

    test('a file writing codes (IMP-02): no code is NT\$', () {
      const file =
          '日期,類型,金額,帳戶,分類,台幣金額\n'
          '2026-10-03,支出,300,國泰,飲食日常,\n'
          '2026-10-04,支出,USD 12.50,國泰,飲食日常,400\n';
      final found = _import(book, file);
      expect(found.asking, isEmpty);
      expect([for (final e in found.entries) e.account], ['a1', 'a2']);
    });
  });
}
