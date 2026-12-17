import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

// Review 123: an account the file gives an id the book has is that
// account, renamed or archived since (asked, it first), never another of
// its name nor one added unasked; what the lines the book holds tell is
// of the id's currency only; an amount of no code in a file writing
// codes is never read in a foreign account's own; an id of the file
// kept as an account's only when of an id's shape, and two names of one
// id two accounts; the offer to add one says when it joins one added.

Entry _line(String id, int amount, String account, {int day = 3, String? to}) =>
    Entry(
      id: id,
      date: DateTime.utc(2026, 10, day),
      type: to == null ? EntryType.expense : EntryType.transfer,
      amount: amount,
      account: account,
      to: to,
      category: to == null ? '飲食日常' : '',
    );

String _export(List<Account> accounts, List<Entry> entries) =>
    toCsv(FakeBook(accounts: accounts).account, entries);

FakeBook _book(List<Account> accounts, {List<Entry>? entries}) => FakeBook(
  accounts: [Account('other', '錢包', AccountKind.cash, 0), ...accounts],
  entries: [...?entries],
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
  book.accounts[i] = Account(
    a.id,
    name,
    a.kind,
    a.opening,
    currency: a.currency,
    archived: a.archived,
  );
}

Map<String, String> _accountOf(Import found) => {
  for (final e in found.entries) e.id: e.account,
};

const _cash = [Account('w1', '現金', AccountKind.cash, 0)];

void main() {
  group('R123-1: an account renamed in the book, a month exported', () {
    // The first month read into an empty book; then the book's account
    // renamed; the next month's export, none of whose lines the book
    // holds, read.
    FakeBook renamed({List<Account> more = const []}) {
      final book = _book(const []);
      _add(book, _import(book, _export(_cash, [_line('f1', 300, 'w1')])));
      expect(book.holdsAccount('w1'), isTrue);
      _rename(book, 'w1', '老公現金');
      book.accounts.addAll(more);
      return book;
    }

    final month = _export(_cash, [_line('f2', 500, 'w1', day: 9)]);

    test('asked, the account of the id first, never one added', () {
      final book = renamed();
      final found = _import(book, month);
      final q = found.asking.single;
      expect(q.key.fileId, 'w1');
      expect([for (final a in q.among) a.id], ['w1']);
      expect(q.renamed, '老公現金');
      expect(
        importAccountQuestionWords(
          q.key.name,
          q.lines,
          q.among.length,
          renamed: q.renamed,
        ),
        contains('的帳戶編號對到帳本的「老公現金」（名稱不同）'),
      );
      expect(found.accounts, isEmpty);
      final read = _import(book, month, {q.key: 'w1'});
      expect(_accountOf(read), {'f2': 'w1'});
      expect(read.accounts, isEmpty);
    });

    test('another 現金 of the book: asked, never booked there unasked', () {
      final book = renamed(
        more: [const Account('mine', '現金', AccountKind.cash, 0)],
      );
      final found = _import(book, month);
      final q = found.asking.single;
      expect([for (final a in q.among) a.id], ['w1', 'mine']);
      expect(found.entries, isEmpty);
    });

    test('renamed in the file: the book\'s account of the id, asked', () {
      final book = _book(_cash);
      final file = _export(
        [const Account('w1', '錢包現金', AccountKind.cash, 0)],
        [_line('f1', 300, 'w1')],
      );
      final q = _import(book, file).asking.single;
      expect([for (final a in q.among) a.id], ['w1']);
      expect(q.renamed, '現金');
      final read = _import(book, file, {q.key: 'w1'});
      expect(_accountOf(read), {'f1': 'w1'});
      expect(read.accounts, isEmpty);
    });

    test('of the id but another currency: not it', () {
      final book = _book([
        const Account('w1', '國泰', AccountKind.bank, 0, currency: 'USD'),
      ]);
      final found = _import(
        book,
        _export(
          [const Account('w1', '國泰', AccountKind.bank, 0)],
          [_line('f1', 300, 'w1')],
        ),
      );
      expect(found.asking, isEmpty);
      final made = found.accounts.single;
      expect((made.name, made.currency), ('國泰', homeCode));
      expect(made.id, isNot('w1'));
      expect(_accountOf(found), {'f1': made.id});
    });
  });

  test('R123-2: a line booked before in another currency\'s account of the '
      'name teaches nothing', () {
    const file = [Account('w1', '國泰', AccountKind.bank, 0, currency: 'USD')];
    // f1, the file's US\$ line, booked in the NT\$ 國泰 by an earlier
    // version.
    final book = _book(
      [
        const Account('n0', '國泰', AccountKind.bank, 0),
        const Account('n1', '國泰', AccountKind.bank, 0, currency: 'USD'),
      ],
      entries: [_line('f1', 1250, 'n0')],
    );
    final found = _import(
      book,
      _export(file, [_line('f1', 1250, 'w1'), _line('f2', 500, 'w1', day: 9)]),
    );
    expect(found.asking, isEmpty);
    expect(_accountOf(found), {'f2': 'n1'});
    expect(found.problems, [
      ImportLineWords.skipped(2, ImportLineWords.inBook),
    ]);
  });

  group('R123-3: a file writing codes, a line by hand of none', () {
    const usd = Account('u1', '國泰', AccountKind.bank, 0, currency: 'USD');
    final file =
        '${_export([usd], [_line('f1', 1250, 'u1')])}'
        '2026-10-05,支出,100,國泰,飲食日常\r\n';
    final why = ImportLineWords.skipped(
      3,
      importUncodedWords('國泰', kept: 'USD'),
    );

    test('into an empty book: refused, said why', () {
      final found = _import(_book(const []), file);
      expect(found.asking, isEmpty);
      expect(_accountOf(found), {'f1': 'u1'});
      expect(found.problems, [why]);
      expect(found.accounts, hasLength(1));
    });

    test('into a book of the US\$ account: the same', () {
      final found = _import(_book([usd]), file);
      expect(found.asking, isEmpty);
      expect(_accountOf(found), {'f1': 'u1'});
      expect(found.problems, [why]);
    });

    test('a book of a NT\$ 國泰 too: booked there', () {
      final found = _import(
        _book([usd, const Account('n0', '國泰', AccountKind.bank, 0)]),
        file,
      );
      expect(found.problems, isEmpty);
      expect(found.entries.last.account, 'n0');
    });
  });

  group('R123-4: an account found by its id archived since: asked', () {
    const archived = Account('w1', '現金', AccountKind.cash, 0, archived: true);

    test('by its id', () {
      final book = _book([archived]);
      final file = _export(_cash, [_line('f1', 300, 'w1')]);
      final q = _import(book, file).asking.single;
      expect([for (final a in q.among) a.id], ['w1']);
      expect((q.archived, q.renamed), (true, null));
      expect(
        importAccountQuestionWords(q.key.name, 1, 1, archived: true),
        contains('已封存'),
      );
      expect(_accountOf(_import(book, file, {q.key: 'w1'})), {'f1': 'w1'});
    });

    test('by a line the book holds', () {
      final book = _book(
        [const Account('n0', '現金', AccountKind.cash, 0, archived: true)],
        entries: [_line('f1', 300, 'n0')],
      );
      final file = _export(_cash, [
        _line('f1', 300, 'w1'),
        _line('f2', 500, 'w1', day: 9),
      ]);
      final q = _import(book, file).asking.single;
      expect([for (final a in q.among) a.id], ['n0']);
      expect(q.archived, isTrue);
      expect(_accountOf(_import(book, file, {q.key: 'n0'})), {'f2': 'n0'});
    });
  });

  group('R123-7: the ids a file gives its accounts', () {
    test('of no account id\'s shape: a new id', () {
      final found = _import(
        _book(const []),
        _export(
          [const Account('w1:instalments', '現金', AccountKind.cash, 0)],
          [_line('f1', 300, 'w1:instalments')],
        ),
      );
      final made = found.accounts.single;
      expect(made.id, isNot(contains(':')));
      expect(_accountOf(found), {'f1': made.id});
    });

    test(
      'one of the app\'s own shape, or a word as the demo book\'s: kept',
      () {
        final found = _import(
          _book(const []),
          _export(
            [
              const Account('cash', '現金', AccountKind.cash, 0),
              const Account(
                '0190c2d4-5e6f-7a8b-9c0d-1e2f3a4b5c6d',
                '銀行',
                AccountKind.bank,
                0,
              ),
            ],
            [
              _line('f1', 300, 'cash'),
              _line('f2', 300, '0190c2d4-5e6f-7a8b-9c0d-1e2f3a4b5c6d'),
            ],
          ),
        );
        expect(
          [for (final a in found.accounts) a.id],
          ['cash', '0190c2d4-5e6f-7a8b-9c0d-1e2f3a4b5c6d'],
        );
      },
    );

    test('one id of two names: two accounts, never merged', () {
      final text =
          '${_export([const Account('cash', '隨身現金', AccountKind.cash, 0)], [_line('f1', 300, 'cash')])}'
          '${_export([const Account('cash', '零用金', AccountKind.cash, 0)], [_line('f2', 500, 'cash')]).split('\r\n').skip(1).join('\r\n')}';
      final found = _import(_book(const []), text);
      expect(found.asking, isEmpty);
      final byName = {for (final a in found.accounts) a.name: a.id};
      expect(byName.keys, ['隨身現金', '零用金']);
      expect(byName['隨身現金'], 'cash');
      expect(_accountOf(found), {'f1': 'cash', 'f2': byName['零用金']});
    });
  });

  group('R123-6: the offer to add an account says what it does', () {
    // The file's id is of no id's shape: the account added for it has an id
    // made anew each read, never offered.
    final file =
        '${_export([const Account('a:b', '現金', AccountKind.cash, 0)], [_line('f1', 300, 'a:b')])}'
        '2026-10-05,支出,999,現金,飲食日常\r\n';
    final book = _book([
      const Account('mine', '現金', AccountKind.cash, 0),
      const Account('yours', '現金', AccountKind.cash, 0),
    ]);

    test('joining the one added: said so, and so it is', () {
      final found = _import(book, file);
      final first = found.asking.first;
      expect(first.key.fileId, 'a:b');
      final asked = _import(book, file, {first.key: addAccountAnswer});
      final q = asked.asking.single;
      expect(q.key.fileId, isNull);
      expect([for (final a in q.among) a.id], ['mine', 'yours']);
      expect(q.joins, isTrue);
      expect(importAccountAddWords('現金', joins: q.joins), '記到這次新增的「現金」帳戶');
      final read = _import(book, file, {
        first.key: addAccountAnswer,
        q.key: joinAddedAnswer,
      });
      final made = read.accounts.single;
      expect(_accountOf(read).values.toSet(), {made.id});
    });

    test('none added: a new one, said so', () {
      final found = _import(
        book,
        '日期,類型,金額,帳戶,分類\n'
        '2026-10-05,支出,999,現金,飲食日常\n'
        '2026-10-05,支出,999,現金,飲食日常\n',
      );
      final q = found.asking.single;
      expect(q.joins, isFalse);
      expect(importAccountAddWords('現金', joins: q.joins), '新增一個「現金」帳戶');
    });
  });
}
