import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

// Review 125: an account of the file booked before in the book's own of
// its name, renamed since, is asked about, it first; what lines of one
// name of an id teach is never another name's; an account taken for one
// of the file is never offered for another; of an id of two names, the
// one of the book's account's name is it; to add one adds one, whatever
// is answered after; what a foreign account got names its currency.

const _head = '日期,類型,金額,帳戶,分類,編號,帳戶編號\n';

FakeBook _book(List<Account> accounts) => FakeBook(
  accounts: [const Account('other', '錢包', AccountKind.cash, 0), ...accounts],
);

Import _import(FakeBook book, String text, [Map<AccountKey, String>? chosen]) =>
    importCsv(book, text, fallback: 'other', accounts: chosen ?? const {});

void _add(FakeBook book, Import found) {
  book.accounts.addAll(found.accounts);
  book.entries.addAll(found.entries);
}

void _rename(FakeBook book, String id, String name) {
  final i = book.accounts.indexWhere((a) => a.id == id);
  final a = book.accounts[i];
  book.accounts[i] = Account(a.id, name, a.kind, a.opening);
}

Map<String, String> _accountOf(Import found) => {
  for (final e in found.entries) e.id: e.account,
};

void main() {
  group('R125-1: booked in the book\'s own 現金, renamed since', () {
    for (final id in ['w1', 'a:1']) {
      test('the file\'s account $id: asked, it first, by what it is now', () {
        // A new book's 現金, of an id of its own, took the file's 現金.
        final book = _book([const Account('mine', '現金', AccountKind.cash, 0)]);
        final first = _import(
          book,
          '${_head}2026-10-01,支出,10,現金,飲食日常,f1,$id\n',
        );
        expect(_accountOf(first), {'f1': 'mine'});
        _add(book, first);
        _rename(book, 'mine', '老公現金');
        final whole =
            '$_head'
            '2026-10-01,支出,10,現金,飲食日常,f1,$id\n'
            '2026-10-05,支出,20,現金,飲食日常,f2,$id\n';
        final found = _import(book, whole);
        final q = found.asking.single;
        expect([for (final a in q.among) a.id], ['mine']);
        expect((q.renamed, q.archived, q.learned), ('老公現金', false, true));
        expect(
          importAccountQuestionWords(
            q.key.name,
            q.lines,
            q.among.length,
            renamed: q.renamed,
            learned: q.learned,
          ),
          '檔案裡的「現金」（1 行）先前匯入的幾行記在帳本的「老公現金」（名稱不同），要記到哪一個？（它列第一）',
        );
        expect(found.accounts, isEmpty);
        final read = _import(book, whole, {q.key: 'mine'});
        expect(_accountOf(read), {'f2': 'mine'});
        expect(read.accounts, isEmpty);
      });
    }
  });

  test('R125-2: what lines of one name of an id teach is never another '
      'name\'s', () {
    final book = _book(const []);
    const lines =
        '$_head'
        '2026-10-01,支出,USD 1.00,國泰,飲食日常,f1,p+q\n'
        '2026-10-02,支出,USD 2.00,現金,飲食日常,f2,p+q\n';
    final first = _import(book, lines);
    _add(book, first);
    final byName = {for (final a in first.accounts) a.name: a.id};
    final found = _import(
      book,
      '${lines}2026-10-05,支出,USD 3.00,國泰,飲食日常,f3,p+q\n',
    );
    expect(found.asking, isEmpty);
    expect(_accountOf(found), {'f3': byName['國泰']});
  });

  test('R125-3: an account of the book taken for one account of the file is '
      'never offered for another', () {
    final book = _book(const [
      Account('w1', '老公現金', AccountKind.cash, 0),
      Account('mine', '現金', AccountKind.cash, 0),
    ]);
    const text =
        '$_head'
        '2026-10-05,支出,20,現金,飲食日常,f1,w1\n'
        '2026-10-06,支出,30,現金,飲食日常,f2,w2\n';
    final q = _import(book, text).asking.single;
    expect(q.key.fileId, 'w1');
    expect([for (final a in q.among) a.id], ['w1']);
    final read = _import(book, text, {q.key: 'w1'});
    expect(_accountOf(read), {'f1': 'w1', 'f2': 'mine'});
  });

  test('R125-5: of an id of two names, the one of the book\'s account\'s '
      'name is it, whatever the order written', () {
    final book = _book(const []);
    _add(book, _import(book, '${_head}2026-10-01,支出,10,零用金,飲食日常,f1,cash\n'));
    final found = _import(
      book,
      '$_head'
      '2026-10-05,支出,20,隨身現金,飲食日常,f2,cash\n'
      '2026-10-06,支出,30,零用金,飲食日常,f3,cash\n',
    );
    expect(found.asking, isEmpty);
    final made = found.accounts.single;
    expect(made.name, '隨身現金');
    expect(_accountOf(found), {'f2': made.id, 'f3': 'cash'});
  });

  group('R125-4: to add one adds one, whatever is answered after', () {
    test('two lines by hand of the name: one account added, said so', () {
      final book = _book(const [
        Account('a', '現金', AccountKind.cash, 0),
        Account('b', '現金', AccountKind.cash, 0),
      ]);
      const text =
          '日期,類型,金額,帳戶,分類\n'
          '2026-10-03,支出,100,現金,飲食日常\n'
          '2026-10-04,支出,200,現金,飲食日常\n';
      final q = _import(book, text).asking.single;
      expect(q.joins, isFalse);
      final read = _import(book, text, {q.key: addAccountAnswer});
      expect(read.joining, isEmpty);
      final made = read.accounts.single;
      expect(_accountOf(read).values.toSet(), {made.id});
    });

    // The file's id of no id's shape: the account added for it is made
    // anew each read.
    const text =
        '日期,類型,金額,帳戶,分類,帳戶編號\n'
        '2026-10-01,支出,300,現金,飲食日常,a:b\n'
        '2026-10-02,支出,500,現金,飲食日常,\n';
    final book = _book(const [
      Account('w1', '現金', AccountKind.cash, 0),
      Account('w2', '現金', AccountKind.cash, 0),
    ]);
    final asked = _import(book, text).asking;
    final (file, hand) = (asked.first.key, asked.last.key);

    test('the line by hand first, then the file\'s: two added', () {
      expect((file.fileId, hand.fileId), ('a:b', null));
      expect(asked.last.joins, isFalse);
      final read = _import(book, text, {
        hand: addAccountAnswer,
        file: addAccountAnswer,
      });
      expect(read.asking, isEmpty);
      expect(read.joining, isEmpty);
      expect(read.accounts, hasLength(2));
      expect(_accountOf(read).values.toSet(), hasLength(2));
    });

    test('the file\'s first: to add one, or to join it, as answered', () {
      final then = _import(book, text, {file: addAccountAnswer});
      final q = then.asking.single;
      expect(q.joins, isTrue);
      final added = _import(book, text, {
        file: addAccountAnswer,
        hand: addAccountAnswer,
      });
      expect(added.accounts, hasLength(2));
      final joined = _import(book, text, {
        file: addAccountAnswer,
        hand: joinAddedAnswer,
      });
      expect(joined.joining, {hand});
      expect(_accountOf(joined).values.toSet(), {joined.accounts.single.id});
    });

    test('to join one added, none added: asked again', () {
      final read = _import(book, text, {file: 'w1', hand: joinAddedAnswer});
      expect(read.asking.single.key, hand);
      expect(read.entries, isEmpty);
    });
  });

  test('R125-6: a file writing codes, a transfer by hand into a foreign '
      'account of what it got in no currency: refused, said why', () {
    final book = _book(const [
      Account('cash', '現金', AccountKind.cash, 0),
      Account('u', '美元戶', AccountKind.bank, 0, currency: 'USD'),
    ]);
    const text =
        '日期,類型,金額,帳戶,分類,轉入帳戶,轉入金額\n'
        '2026-10-03,支出,USD 1.00,美元戶,飲食日常,,\n'
        '2026-10-04,轉帳,3200,現金,,美元戶,100\n'
        '2026-10-05,轉帳,3200,現金,,美元戶,USD 100\n';
    final found = _import(book, text);
    expect(found.problems, [
      ImportLineWords.skipped(
        3,
        importUncodedWords('美元戶', kept: 'USD', received: true),
      ),
    ]);
    expect(
      importUncodedWords('美元戶', kept: 'USD', received: true),
      contains('轉入金額沒寫幣別'),
    );
    expect([for (final e in found.entries) e.received], [null, 10000]);
  });
}
