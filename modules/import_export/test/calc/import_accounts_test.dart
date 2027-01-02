import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_accounts.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

// Two accounts of one name, such as a NT$ and a US$ account both
// called 國泰, or two 現金: an export read back books each line to the
// account it was written from, never to the other one.

Entry _spent(String id, int amount, String account, {String? to}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, 3),
  type: to == null ? EntryType.expense : EntryType.transfer,
  amount: amount,
  account: account,
  to: to,
  category: to == null ? '飲食日常' : '',
);

final _rates = {'USD': (32.0, FoundOn.theDay)};

/// [book]'s accounts again, with none of its entries: where an export is
/// read back (another phone, or the book after its entries were lost).
FakeBook _emptied(FakeBook book) =>
    FakeBook(accounts: book.accounts, rates: _rates);

/// [text] as an earlier version wrote it: without 帳戶編號 and 轉入帳戶編號,
/// the last two columns.
String _ofBefore(String text) => [
  for (final line in text.split('\r\n'))
    if (line.isNotEmpty) (line.split(',')..length -= 2).join(','),
].join('\n');

String _export(FakeBook book) => toCsv(book.account, book.entries);

Import _import(FakeBook book, String text, {Map<AccountKey, String>? chosen}) =>
    importCsv(book, text, fallback: 'cash', accounts: chosen ?? const {});

Map<String, (String, int)> _booked(Import found) => {
  for (final e in found.entries) e.id: (e.account, e.amount),
};

void main() {
  group('a NT\$ and a US\$ account both called 國泰', () {
    final book = FakeBook(
      accounts: [
        Account('cash', '現金', AccountKind.cash, 0),
        Account('a1', '國泰', AccountKind.bank, 0),
        Account('a2', '國泰', AccountKind.bank, 0, currency: 'USD'),
      ],
      entries: [_spent('e1', 300, 'a1'), _spent('e2', 1250, 'a2')],
      rates: _rates,
    );

    test('the export names each account by its id, and reads back to it', () {
      final text = _export(book);
      expect(text, contains('帳戶編號'));
      final found = _import(_emptied(book), text);
      expect(found.asking, isEmpty);
      expect(found.problems, isEmpty);
      // NT$300 stays NT$300 on 國泰 NT$, never US$300.
      expect(_booked(found), {'e1': ('a1', 300), 'e2': ('a2', 1250)});
      expect(found.accounts, isEmpty);
    });

    test('a file of before, of names alone, is read by name and currency', () {
      final text = _ofBefore(_export(book));
      expect(text, isNot(contains('帳戶編號')));
      final found = _import(_emptied(book), text);
      expect(found.asking, isEmpty);
      expect(_booked(found), {'e1': ('a1', 300), 'e2': ('a2', 1250)});
    });

    test('a book without them gets both, each in its currency', () {
      final found = _import(FakeBook(rates: _rates), _export(book));
      expect(found.problems, isEmpty);
      expect(
        [for (final a in found.accounts) (a.name, a.currency)],
        [('國泰', homeCode), ('國泰', 'USD')],
      );
      final byId = {for (final a in found.accounts) a.id: a.currency};
      expect(
        [for (final e in found.entries) byId[e.account]],
        [homeCode, 'USD'],
      );
    });
  });

  group('two NT\$ accounts both called 現金', () {
    final book = FakeBook(
      accounts: [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('w2', '現金', AccountKind.cash, 0),
      ],
      entries: [
        _spent('f1', 300, 'w1'),
        _spent('f2', 500, 'w2'),
        _spent('f3', 70, 'w2', to: 'w1'),
      ],
    );

    test('the export reads back each to its own', () {
      final found = _import(_emptied(book), _export(book));
      expect(found.asking, isEmpty);
      expect(_booked(found), {
        'f1': ('w1', 300),
        'f2': ('w2', 500),
        'f3': ('w2', 70),
      });
      expect(found.entries.last.to, 'w1');
    });

    test('a file of names alone asks which, reading nothing till then', () {
      final text = _ofBefore(_export(book));
      final asked = _import(_emptied(book), text);
      expect(asked.entries, isEmpty);
      expect(asked.problems, isEmpty);
      expect(asked.waiting, 3);
      final question = asked.asking.single;
      expect(question.key, (name: '現金', currency: null, fileId: null));
      expect([for (final a in question.among) a.id], ['w1', 'w2']);
      // Each line naming it counted once, the transfer's too.
      expect(question.lines, 3);
      // Answered, every line of the name goes where the person said; the
      // transfer between the two, then of one account into itself, is
      // said left out, never booked nor dropped unsaid.
      final found = _import(_emptied(book), text, chosen: {question.key: 'w2'});
      expect(found.asking, isEmpty);
      expect(_booked(found), {'f1': ('w2', 300), 'f2': ('w2', 500)});
      expect(found.problems.single, contains(importSameAccountWords('現金')));
    });

    test('an answer naming none of them is asked again', () {
      final text = _ofBefore(_export(book));
      final found = _import(
        _emptied(book),
        text,
        chosen: {(name: '現金', currency: null, fileId: null): 'gone'},
      );
      expect(found.asking, hasLength(1));
      expect(found.entries, isEmpty);
    });
  });

  // An id of the book's of another name is most
  // likely that account renamed; another book's of a like id may be the
  // book's of the name: which, asked, the id's account first, never one
  // taken unasked.
  test('an id of the book, its name not the same, is asked about', () {
    final book = FakeBook(
      accounts: [
        Account('cash', '現金', AccountKind.cash, 0),
        Account('x', '郵局', AccountKind.bank, 0),
      ],
    );
    const text =
        '日期,類型,金額,帳戶,分類,帳戶編號\n'
        '2026-10-03,支出,120,郵局,飲食日常,cash\n';
    final q = _import(book, text).asking.single;
    expect([for (final a in q.among) a.id], ['cash', 'x']);
    expect(q.renamed, '現金');
    // What was found said, never that it is the same
    // account.
    expect(
      importAccountQuestionWords(
        q.key.name,
        q.lines,
        q.among.length,
        renamed: q.renamed,
      ),
      '檔案裡的「郵局」（1 行）的帳戶編號對到帳本的「現金」（名稱不同），要記到哪一個？（它列第一）',
    );
    final found = _import(book, text, chosen: {q.key: 'x'});
    expect(_booked(found).values.single, ('x', 120));
  });

  test('a line read on its own, not noted first, is found by its id as the '
      'others are, and asked about once when its account is unsure', () {
    final found = ImportAccounts(
      FakeBook(
        accounts: [
          Account('cash', '現金', AccountKind.cash, 0),
          Account('a1', '國泰', AccountKind.bank, 0),
          Account('b1', '郵局', AccountKind.bank, 0),
          Account('b2', '郵局', AccountKind.bank, 0),
        ],
      ),
      'cash',
    );
    expect(found.find('國泰', fileId: 'theirs'), 'a1');
    expect(found.find('國泰', fileId: 'theirs'), 'a1');
    for (var read = 0; read < 2; read++) {
      expect(found.find('郵局', fileId: 'other'), isNull);
    }
    final asked = found.questions.single;
    expect([for (final a in asked.among) a.id], ['b1', 'b2']);
    expect(asked.lines, 1);
    expect(found.made, isEmpty);
  });
}
