import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/calc/import_file.dart';
import 'package:ledger_import_export/model/words.dart';

import '../support/fake_book.dart';

// Review 121: an export read again, a later export of the same book, and
// a file of the app's lines and lines written by hand: each account's
// money stays in its own account, found by the id the file gives it, and
// every question asked can be answered.

Entry _line(
  String id,
  int amount,
  String account, {
  String? to,
  int day = 3,
  String note = '',
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: to == null ? EntryType.expense : EntryType.transfer,
  amount: amount,
  account: account,
  to: to,
  note: note,
  category: to == null ? '飲食日常' : '',
);

/// The book written from: two NT$ 現金, w1 and w2.
FakeBook _source(List<Entry> entries) => FakeBook(
  accounts: [
    Account('w1', '現金', AccountKind.cash, 0),
    Account('w2', '現金', AccountKind.cash, 0),
  ],
  entries: entries,
);

String _export(List<Entry> entries) => toCsv(_source(entries).account, entries);

FakeBook _book(List<Account> accounts, {List<Entry>? entries}) => FakeBook(
  accounts: [Account('other', '錢包', AccountKind.cash, 0), ...accounts],
  entries: [...?entries],
);

Import _import(FakeBook book, String text, [Map<AccountKey, String>? chosen]) =>
    importCsv(book, text, fallback: 'other', accounts: chosen ?? const {});

/// [found] added to [book], as the app adds it.
void _add(FakeBook book, Import found) {
  book.accounts.addAll(found.accounts);
  book.entries.addAll(found.entries);
}

Map<String, String> _accountOf(Import found) => {
  for (final e in found.entries) e.id: e.account,
};

/// A line of 現金 written by hand, of no account id, after the app's.
String _byHand(String text, {String day = '2026-10-05'}) =>
    '$text$day,支出,999,現金,飲食日常${',' * 15}\r\n';

void main() {
  group('R121-1: a later export read again', () {
    test('an account added keeps the id the file gives it', () {
      final book = _book(const []);
      final first = _import(book, _export([_line('f1', 300, 'w1')]));
      expect([for (final a in first.accounts) a.id], ['w1']);
      _add(book, first);
      // w2 has its first entry since: never booked in w1's account.
      final again = _import(
        book,
        _export([_line('f1', 300, 'w1'), _line('f2', 500, 'w2')]),
      );
      expect(again.asking, isEmpty);
      expect(_accountOf(again), {'f2': 'w2'});
      expect([for (final a in again.accounts) (a.id, a.name)], [('w2', '現金')]);
    });

    test('the lines the book holds say which account is which', () {
      // Read by a version that gave the account a new id, n0.
      final book = _book(
        [Account('n0', '現金', AccountKind.cash, 0)],
        entries: [_line('f1', 300, 'n0')],
      );
      final again = _import(
        book,
        _export([_line('f1', 300, 'w1'), _line('f2', 500, 'w2')]),
      );
      expect(again.asking, isEmpty);
      expect(_accountOf(again), {'f2': 'w2'});
      // And w1's new lines go to n0, unasked.
      final later = _import(
        book,
        _export([_line('f1', 300, 'w1'), _line('f3', 70, 'w1')]),
      );
      expect(later.asking, isEmpty);
      expect(_accountOf(later), {'f3': 'n0'});
    });
  });

  test('R121-2: two read before by other ids are each found, unasked', () {
    final book = _book(
      [
        Account('n0', '現金', AccountKind.cash, 0),
        Account('n1', '現金', AccountKind.cash, 0),
      ],
      entries: [_line('f1', 300, 'n0'), _line('f2', 500, 'n1')],
    );
    final found = _import(
      book,
      _export([
        _line('f1', 300, 'w1'),
        _line('f2', 500, 'w2'),
        _line('f3', 40, 'w2'),
        _line('f4', 60, 'w1'),
        _line('f5', 10, 'w2', to: 'w1'),
      ]),
    );
    expect(found.asking, isEmpty);
    expect(found.problems, everyElement(endsWith(ImportLineWords.inBook)));
    expect(_accountOf(found), {'f3': 'n1', 'f4': 'n0', 'f5': 'n1'});
    expect(found.entries.last.to, 'n0');
  });

  test('R121-2: what is asked shows lines, and each account its latest', () {
    final book = _book(
      [
        Account('v1', '現金', AccountKind.cash, 0),
        Account('v2', '現金', AccountKind.cash, 0),
      ],
      entries: [
        _line('b1', 120, 'v1', day: 1, note: '早餐'),
        _line('b2', 80, 'v1', day: 2, note: '午餐'),
      ],
    );
    final asked = _import(
      book,
      _export([
        _line('f1', 300, 'w1', note: '晚餐'),
        _line('f2', 500, 'w2', note: '房租', day: 4),
      ]),
    );
    final [first, second] = asked.asking;
    expect(first.several, isTrue);
    expect(first.examples, [(day: '2026-10-03', amount: '300', what: '晚餐')]);
    expect(second.examples, [(day: '2026-10-04', amount: '500', what: '房租')]);
    expect(first.latest, {'v1': (day: '2026-10-02', amount: '80', what: '午餐')});
    expect(first.adding, isEmpty);
    final words = importAccountQuestionWords(
      '現金',
      first.lines,
      first.among.length,
      several: first.several,
      examples: first.examples,
    );
    expect(words, contains('2026-10-03 300 晚餐'));
    expect(words, isNot(contains('第 1 個')));
    expect(
      importAccountLatestWords(first.latest['v1']),
      '最近一筆 2026-10-02 80 午餐',
    );
    expect(importAccountLatestWords(first.latest['v2']), '還沒有紀錄');
  });

  group('R121-3: a file of the app\'s lines and one by hand', () {
    final text = _byHand(
      _export([
        _line('f1', 300, 'w1'),
        _line('f2', 500, 'w2'),
        _line('f3', 70, 'w2', to: 'w1'),
      ]),
    );

    test('the accounts added are offered, and the answer stays one', () {
      final book = _book(const []);
      final asked = _import(book, text);
      final question = asked.asking.single;
      expect(question.key.fileId, isNull);
      expect([for (final a in question.among) a.id], ['w1', 'w2']);
      expect(question.adding, {'w1', 'w2'});
      expect(question.latest['w1']?.amount, '300');
      final found = _import(book, text, {question.key: 'w2'});
      expect(found.asking, isEmpty);
      expect(found.problems, isEmpty);
      expect(found.entries.where((e) => e.amount == 999).single.account, 'w2');
      expect(found.accounts.map((a) => a.id), ['w1', 'w2']);
    });

    test('every run of answers comes to an end', () {
      final book = _book([Account('v9', '現金', AccountKind.cash, 0)]);
      // Each answer offered, each time, for up to four reads.
      var runs = 0;
      void walk(Map<AccountKey, String> chosen, int depth) {
        final found = _import(book, text, chosen);
        if (found.asking.isEmpty) {
          runs++;
          expect(found.entries, isNotEmpty);
          return;
        }
        expect(depth, lessThan(4), reason: 'still asking after $chosen');
        final q = found.asking.first;
        for (final answer in [
          for (final a in q.among) a.id,
          addAccountAnswer,
        ]) {
          walk({...chosen, q.key: answer}, depth + 1);
        }
      }

      walk(const {}, 0);
      expect(runs, greaterThan(1));
    });
  });

  test('R121-4: the line by hand first or last reads the same', () {
    final app = _export([_line('f1', 300, 'w1'), _line('f2', 500, 'w2')]);
    final [head, ...rest] = app.split('\r\n');
    final last = _byHand(app);
    final first = [head, _byHand('').trim(), ...rest].join('\r\n');
    Import read(String text) {
      final book = _book(const []);
      final asked = _import(book, text);
      expect(asked.asking.single.key.fileId, isNull);
      return _import(book, text, {asked.asking.single.key: 'w1'});
    }

    final (a, b) = (read(last), read(first));
    expect(a.accounts.map((x) => x.id), ['w1', 'w2']);
    expect(b.accounts.map((x) => x.id), ['w1', 'w2']);
    String byAmount(Import f) => [
      for (final e in [...f.entries]..sort((x, y) => x.amount - y.amount))
        '${e.amount}:${e.account}',
    ].join(' ');
    expect(byAmount(a), byAmount(b));
  });

  test('R121-6: a line left out for its day asks nothing', () {
    final book = _book([Account('v1', '現金', AccountKind.cash, 0)]);
    final text = _export([
      _line('f1', 300, 'w1'),
      // Beyond the last day an entry may be dated on.
      Entry(
        id: 'f2',
        date: DateTime.utc(2030, 1, 1),
        type: EntryType.expense,
        amount: 500,
        account: 'w2',
        category: '飲食日常',
      ),
    ]);
    final found = _import(book, text);
    expect(found.asking, isEmpty);
    expect(_accountOf(found), {'f1': 'v1'});
    expect(found.problems.single, startsWith('第 3 行'));
  });

  group('R121-7: the book has only an archived account of the name', () {
    final archived = Account('v1', '現金', AccountKind.cash, 0, archived: true);

    test('of the app\'s file: asked, it or one added', () {
      final book = _book([archived]);
      final text = _export([_line('f1', 300, 'w1')]);
      final asked = _import(book, text);
      final q = asked.asking.single;
      expect([for (final a in q.among) a.id], ['v1']);
      expect(
        importAccountQuestionWords('現金', q.lines, 1, examples: q.examples),
        contains('已封存'),
      );
      expect(_accountOf(_import(book, text, {q.key: 'v1'})), {'f1': 'v1'});
      final added = _import(book, text, {q.key: addAccountAnswer});
      expect(_accountOf(added), {'f1': 'w1'});
    });

    test('of names alone: asked too', () {
      final book = _book([archived]);
      const text =
          '日期,類型,金額,帳戶,分類\n'
          '2026-10-03,支出,300,現金,飲食日常\n'
          '2026-10-04,支出,200,現金,飲食日常\n';
      final q = _import(book, text).asking.single;
      expect(q.lines, 2);
      final added = _import(book, text, {q.key: addAccountAnswer});
      expect(added.accounts.single.archived, isFalse);
      expect(added.entries.map((e) => e.account).toSet(), {
        added.accounts.single.id,
      });
    });
  });

  group('a name of two currencies, by names alone', () {
    const head = '日期,類型,金額,帳戶,分類,台幣金額\n';
    List<String?> currencies(Import found) {
      final kept = {for (final a in found.accounts) a.id: a.currency};
      return [for (final e in found.entries) kept[e.account]];
    }

    test('NT\$ first, then US\$: an account added for each', () {
      const text =
          '${head}2026-10-03,支出,300,國泰,飲食日常,\n'
          '2026-10-04,支出,USD 12.50,國泰,飲食日常,400\n'
          '2026-10-05,支出,20,國泰,飲食日常,\n';
      final found = _import(_book(const []), text);
      expect(found.problems, isEmpty);
      expect([for (final a in found.accounts) a.currency], [homeCode, 'USD']);
      expect(currencies(found), [homeCode, 'USD', homeCode]);
    });

    test('US\$ first: a later amount of no code is NT\$, never US\$', () {
      const text =
          '${head}2026-10-03,支出,USD 12.50,國泰,飲食日常,400\n'
          '2026-10-04,支出,300,國泰,飲食日常,\n';
      final found = _import(_book(const []), text);
      expect(found.problems, isEmpty);
      expect(currencies(found), ['USD', homeCode]);
      expect(found.entries.last.amount, 300);
    });
  });
}
