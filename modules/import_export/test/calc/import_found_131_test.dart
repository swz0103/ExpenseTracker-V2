import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';

import '../support/fake_book.dart';

// Review 131: what the lines the book holds say of a file's account is
// of that account's currency only (R131-1); and fixed cases of the
// merges across imports no random case had caught (R131-3: M6, M13,
// M15).

const _head = '日期,類型,金額,帳戶,分類,編號,帳戶編號\n';

final _rates = {'USD': (32.0, FoundOn.theDay)};

Entry _spent(String id, String account, int day, {int amount = 100}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.expense,
  amount: amount,
  account: account,
  category: '飲食日常',
);

FakeBook _book(List<Account> accounts, [List<Entry> entries = const []]) =>
    FakeBook(
      accounts: [
        const Account('other', '錢包', AccountKind.cash, 0),
        ...accounts,
      ],
      entries: [...entries],
      rates: _rates,
    );

Import _import(
  FakeBook book,
  String text, [
  Map<AccountKey, String> chosen = const {},
]) => importCsv(book, text, fallback: 'other', accounts: chosen);

Map<String, String> _accountOf(Import found) => {
  for (final e in found.entries) e.id: e.account,
};

void main() {
  test('R131-1: an id of one name in two currencies; the lines the book '
      'holds of the NT\$ one say nothing of the US\$ one, never read '
      'before, which is added unasked', () {
    final book = _book(
      const [
        Account('cash', '零用金', AccountKind.cash, 0),
        Account('usd1', '美金戶', AccountKind.bank, 0, currency: 'USD'),
      ],
      [_spent('f1', 'cash', 1)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,100,零用金,飲食日常,f1,cash\n'
        '2026-10-02,支出,USD 3.00,零用金,飲食日常,f2,cash\n'
        '2026-10-03,支出,200,零用金,飲食日常,f3,cash\n';
    final found = _import(book, text);
    expect(found.asking, isEmpty, reason: 'not 先前匯入過 (lost)');
    final added = found.accounts.single;
    expect((added.name, added.currency), ('零用金', 'USD'));
    expect(_accountOf(found), {'f2': added.id, 'f3': 'cash'});
  });

  test('R131-1: a US\$ line an earlier version booked in an NT\$ account '
      'says nothing of the NT\$ account of the same id and name', () {
    // f1, US\$ 3.00, booked in the NT\$ 玉山 (R123-2); the NT\$ 零用金 of
    // the same id is the book's NT\$ 零用金, by its name, unasked: never
    // "先前匯入的幾行記在帳本的「玉山」".
    final book = _book(
      const [
        Account('yu', '玉山', AccountKind.bank, 0),
        Account('cash', '零用金', AccountKind.cash, 0),
      ],
      [_spent('f1', 'yu', 1)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,USD 3.00,零用金,飲食日常,f1,a:x\n'
        '2026-10-02,支出,100,零用金,飲食日常,f2,a:x\n';
    final found = _import(book, text);
    expect(found.asking, isEmpty);
    expect(_accountOf(found), {'f2': 'cash'});
  });

  test('R131-5: a transfer by hand from NT\$ into a US\$ account this '
      'import adds, what it received not written: left out, as the book '
      'refuses it', () {
    final book = _book(const [Account('cash', '現金', AccountKind.cash, 0)]);
    const text =
        '日期,類型,金額,帳戶,分類,轉入帳戶,轉入金額,編號,帳戶編號\n'
        '2026-10-01,支出,USD 1.00,美元戶,飲食日常,,,f1,a:u\n'
        '2026-10-02,轉帳,3200,現金,,美元戶,,,\n';
    final found = _import(book, text);
    expect(found.asking, isEmpty);
    expect(found.accounts.single.currency, 'USD');
    expect([for (final e in found.entries) e.id], ['f1']);
    expect(found.skipped, 1);
    expect(found.problems.single, startsWith('第 3 行：'));
  });

  test('R131-3 (M6): an account of the book holding the lines of two '
      'accounts of the file, one of them with no new line, is asked '
      'about for the other', () {
    // X holds f1 of w1 and f2 of w2 (put together earlier); the file
    // has w1's f1 only and w2's f2 and a new f3. w2 is asked, X first,
    // "檔案裡另一個帳戶也對到它": never put with w1 unasked.
    final book = _book(
      const [Account('x', '現金', AccountKind.cash, 0)],
      [_spent('f1', 'x', 1), _spent('f2', 'x', 2)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,現金,飲食日常,f1,a:w1\n'
        '2026-10-02,支出,2,現金,飲食日常,f2,a:w2\n'
        '2026-10-03,支出,3,現金,飲食日常,f3,a:w2\n';
    final found = _import(book, text);
    final q = found.asking.single;
    expect(q.key.fileId, 'a:w2');
    expect([for (final a in q.among) a.id].first, 'x');
    expect((q.learned, q.shared), (true, true));
    expect(_accountOf(_import(book, text, {q.key: 'x'})), {'f3': 'x'});
  });

  test('R131-3 (M13): an account found by its id keeps the other account '
      'the book holds its lines in from an account of the file of that '
      'name', () {
    // w1's lines in its own 現金 and, chosen once, in 玉山; v, new,
    // called 玉山 too, never put in w1's 玉山 unasked: a 玉山 of its own.
    final book = _book(
      const [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('b', '玉山', AccountKind.bank, 0),
      ],
      [_spent('f1', 'w1', 1), _spent('f2', 'b', 2)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,現金,飲食日常,f1,w1\n'
        '2026-10-02,支出,2,現金,飲食日常,f2,w1\n'
        '2026-10-03,支出,3,現金,飲食日常,f3,w1\n'
        '2026-10-04,支出,4,玉山,飲食日常,f4,a:v\n';
    final found = _import(book, text);
    expect(found.asking, isEmpty);
    final added = found.accounts.single;
    expect(added.name, '玉山');
    expect(_accountOf(found), {'f3': 'w1', 'f4': added.id});
  });

  test('R131-3 (M15): the accounts the book holds the lines of an account '
      'of the file in, more than one, are kept from another account of '
      'the file by name', () {
    // w's lines in 現金 and in 玉山 (asked, both offered); v, new, called
    // 玉山, never put in w's 玉山 unasked.
    final book = _book(
      const [
        Account('a1', '現金', AccountKind.cash, 0),
        Account('b', '玉山', AccountKind.bank, 0),
      ],
      [_spent('f1', 'a1', 1), _spent('f2', 'b', 2)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,現金,飲食日常,f1,a:w\n'
        '2026-10-02,支出,2,現金,飲食日常,f2,a:w\n'
        '2026-10-03,支出,3,現金,飲食日常,f3,a:w\n'
        '2026-10-04,支出,4,玉山,飲食日常,f4,a:v\n';
    final found = _import(book, text);
    final q = found.asking.single;
    expect(q.key.fileId, 'a:w');
    expect({for (final a in q.among) a.id}, containsAll(['a1', 'b']));
    final read = _import(book, text, {q.key: 'a1'});
    final added = read.accounts.single;
    expect(added.name, '玉山');
    expect(_accountOf(read), {'f3': 'a1', 'f4': added.id});
  });
}
