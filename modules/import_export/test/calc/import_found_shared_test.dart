import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

// Review 129: an account of the book found for two accounts of the file,
// by its id or by the lines the book holds, is asked about for each,
// never passed over for a namesake, nor given to a third by its name;
// an answer the read no longer follows is said so; a question offers
// where the lines the book holds are; a file's account read before,
// its lines in no account of its name and currency, is asked about.

const _head = '日期,類型,金額,帳戶,分類,編號,帳戶編號\n';

final _rates = {'USD': (32.0, FoundOn.theDay)};

Entry _spent(String id, String account, int day) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.expense,
  amount: 100 * day,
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

List<String> _ids(AccountQuestion q) => [for (final a in q.among) a.id];

void main() {
  test('R129-1: an account learned, found by its id for another account of '
      'the file, is asked about, never passed over for a namesake', () {
    // w1 read in by its id; a month's export of w2 alone put in w1.
    final book = _book(
      const [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('mine', '現金', AccountKind.cash, 0),
      ],
      [_spent('f1', 'w1', 1), _spent('f3', 'w1', 3)],
    );
    const whole =
        '$_head'
        '2026-10-01,支出,1,現金,飲食日常,f1,w1\n'
        '2026-10-03,支出,3,現金,飲食日常,f3,w2\n'
        '2026-10-05,支出,5,現金,飲食日常,f5,w2\n'
        '2026-10-06,支出,6,現金,飲食日常,f6,w1\n';
    final found = _import(book, whole);
    final q = found.asking.single;
    expect(q.key.fileId, 'w2');
    expect(_ids(q), ['w1', 'mine']);
    expect((q.learned, q.shared, q.renamed), (true, true, null));
    expect(
      importAccountQuestionWords(
        q.key.name,
        q.lines,
        q.among.length,
        renamed: q.renamed,
        learned: q.learned,
        shared: q.shared,
      ),
      '檔案裡的「現金」（1 行）先前匯入的幾行記在帳本的「現金」'
      '（檔案裡另一個帳戶也對到它），要記到哪一個？（它列第一）'
      '那個帳戶的行可能都已在帳本裡，所以不一定另有一題。',
    );
    expect(found.accounts, isEmpty);
    expect(_accountOf(_import(book, whole, {q.key: 'w1'})), {
      'f5': 'w1',
      'f6': 'w1',
    });
    // No namesake: still asked, never one added unasked.
    book.accounts.removeWhere((a) => a.id == 'mine');
    final alone = _import(book, whole);
    expect(_ids(alone.asking.single), ['w1']);
    expect(alone.accounts, isEmpty);
  });

  test('R129-1: of an id of two names, the book holding one\'s lines in '
      'the account now of the other\'s name: each asked', () {
    // The book's u0 held 零用金's lines, then was renamed 國泰, the
    // file's other name of the id.
    final book = _book(
      const [Account('u0', '國泰', AccountKind.bank, 0)],
      [_spent('f1', 'u0', 1)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,零用金,飲食日常,f1,u0\n'
        '2026-10-02,支出,2,零用金,飲食日常,f2,u0\n'
        '2026-10-03,支出,3,國泰,飲食日常,f3,u0\n';
    final found = _import(book, text);
    expect([for (final q in found.asking) q.key.name], ['零用金', '國泰']);
    final [lines, named] = found.asking;
    expect(_ids(lines), ['u0']);
    expect((lines.renamed, lines.learned, lines.shared), ('國泰', false, true));
    expect(_ids(named), ['u0']);
    expect((named.renamed, named.shared), (null, true));
    expect(found.accounts, isEmpty);
    final read = _import(book, text, {
      lines.key: addAccountAnswer,
      named.key: 'u0',
    });
    expect(read.accounts.single.name, '零用金');
    expect(_accountOf(read), {'f2': read.accounts.single.id, 'f3': 'u0'});
  });

  test('R129-1: of an id of two names, the book holding neither\'s lines, '
      'the account renamed: each asked', () {
    // A month's export: the file's two names of u0, the book's renamed.
    final book = _book(const [Account('u0', '國泰改', AccountKind.bank, 0)]);
    const text =
        '$_head'
        '2026-10-02,支出,2,現金,飲食日常,f2,u0\n'
        '2026-10-03,支出,3,國泰,飲食日常,f3,u0\n';
    final found = _import(book, text);
    expect([for (final q in found.asking) q.key.name], ['現金', '國泰']);
    for (final q in found.asking) {
      expect(_ids(q), ['u0']);
      expect((q.renamed, q.shared), ('國泰改', true));
    }
    expect(found.accounts, isEmpty);
  });

  test('R129-1: of an id of two names, the one of the account\'s name whose '
      'lines the book holds elsewhere is where they are', () {
    // u0 holds 國泰's lines; 現金's are in n1, u0 since renamed 現金.
    final book = _book(
      const [
        Account('u0', '現金', AccountKind.bank, 0),
        Account('n1', '現金', AccountKind.cash, 0),
      ],
      [_spent('f1', 'u0', 1), _spent('f2', 'n1', 2)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,國泰,飲食日常,f1,u0\n'
        '2026-10-02,支出,2,現金,飲食日常,f2,u0\n'
        '2026-10-03,支出,3,國泰,飲食日常,f3,u0\n'
        '2026-10-04,支出,4,現金,飲食日常,f4,u0\n';
    final found = _import(book, text);
    final q = found.asking.single;
    expect(q.key.name, '國泰');
    expect((q.renamed, q.shared), ('現金', false));
    expect(_accountOf(_import(book, text, {q.key: 'u0'})), {
      'f3': 'u0',
      'f4': 'n1',
    });
  });

  test('R129-2: an account two accounts of the file learned is asked about '
      'for each, never given to a third by its name', () {
    final book = _book(
      const [Account('X', '老公現金', AccountKind.cash, 0)],
      [_spent('f1', 'X', 1), _spent('f2', 'X', 2)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,現金,飲食日常,f1,w1\n'
        '2026-10-02,支出,2,現金,飲食日常,f2,w2\n'
        '2026-10-03,支出,3,現金,飲食日常,f3,w1\n'
        '2026-10-04,支出,4,現金,飲食日常,f4,w2\n'
        '2026-10-05,支出,5,老公現金,飲食日常,f5,w3\n';
    final found = _import(book, text);
    expect([for (final q in found.asking) q.key.fileId], ['w1', 'w2']);
    for (final q in found.asking) {
      expect(_ids(q), ['X']);
      expect((q.renamed, q.learned, q.shared), ('老公現金', true, true));
    }
    final read = _import(book, text, {
      for (final q in found.asking) q.key: 'X',
    });
    final w3 = read.accounts.single;
    expect((w3.id, w3.name), ('w3', '老公現金'));
    expect(_accountOf(read), {'f3': 'X', 'f4': 'X', 'f5': 'w3'});
  });

  test('R129-2: two accounts of the file learned one of their name: each '
      'asked, not merged by the name unasked', () {
    final book = _book(
      const [Account('X', '現金', AccountKind.cash, 0)],
      [_spent('f1', 'X', 1), _spent('f2', 'X', 2)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,現金,飲食日常,f1,w1\n'
        '2026-10-02,支出,2,國泰,飲食日常,f2,w2\n'
        '2026-10-03,支出,3,現金,飲食日常,f3,w1\n'
        '2026-10-04,支出,4,國泰,飲食日常,f4,w2\n';
    final found = _import(book, text);
    expect([for (final q in found.asking) q.key.fileId], ['w1', 'w2']);
    expect([for (final q in found.asking) q.shared], [true, true]);
    expect([for (final q in found.asking) q.renamed], [null, '現金']);
  });

  group('R129-3: an answer the read no longer follows', () {
    final book = _book(const [
      Account('w1', '老公現金', AccountKind.cash, 0),
      Account('a', '現金', AccountKind.cash, 0),
    ]);
    const text =
        '$_head'
        '2026-10-05,支出,20,現金,飲食日常,f2,w1\n'
        '2026-10-06,支出,30,現金,飲食日常,,\n';
    final file = _import(book, text).asking.single.key;
    final hand = _import(book, text, {
      file: addAccountAnswer,
    }).asking.single.key;

    test('to add one: kept, one added, once the name is asked no more', () {
      final read = _import(book, text, {file: 'w1', hand: addAccountAnswer});
      expect(read.asking, isEmpty);
      expect(read.stale, isEmpty);
      final added = read.accounts.single;
      expect(added.name, '現金');
      expect(read.entries.last.account, added.id);
    });

    test('to put the lines in the one added, none added: said not followed, '
        'the lines in the book\'s one', () {
      final read = _import(book, text, {file: 'w1', hand: joinAddedAnswer});
      expect(read.asking, isEmpty);
      expect(read.stale, {hand});
      expect(read.joining, isEmpty);
      expect(read.entries.last.account, 'a');
    });

    test('an answer followed is never said not followed', () {
      final both = {file: addAccountAnswer, hand: joinAddedAnswer};
      final read = _import(book, text, both);
      expect(read.stale, isEmpty);
      expect(read.joining, {hand});
    });
  });

  test('R129-4: the lines the book holds of an account in another than its '
      'id\'s: that one asked about first, the id\'s offered next', () {
    // u1 renamed; its earlier lines put in n9 (as an answer to add one).
    final book = _book(
      const [
        Account('u1', '國泰改', AccountKind.bank, 0),
        Account('n9', '國泰新', AccountKind.bank, 0),
      ],
      [_spent('f1', 'n9', 1)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,國泰,飲食日常,f1,u1\n'
        '2026-10-02,支出,2,國泰,飲食日常,f2,u1\n';
    final q = _import(book, text).asking.single;
    expect(_ids(q), ['n9', 'u1']);
    expect((q.learned, q.renamed), (true, '國泰新'));
    expect(_accountOf(_import(book, text, {q.key: 'n9'})), {'f2': 'n9'});
  });

  test('review 129: the lines the book holds of an account in two: asked, '
      'both offered', () {
    // w1's lines put in n0, then, as answered, in n3.
    final book = _book(
      const [
        Account('n0', '現金', AccountKind.cash, 0),
        Account('n3', '現金改', AccountKind.cash, 0),
        Account('k', '現金', AccountKind.cash, 0),
      ],
      [_spent('f1', 'n0', 1), _spent('f2', 'n3', 2)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,1,現金,飲食日常,f1,w1\n'
        '2026-10-02,支出,2,現金,飲食日常,f2,w1\n'
        '2026-10-03,支出,3,現金,飲食日常,f3,w1\n';
    final found = _import(book, text);
    final q = found.asking.single;
    expect(_ids(q), ['n0', 'n3', 'k']);
    expect(
      (q.learned, q.renamed, q.archived, q.shared),
      (true, null, false, false),
    );
    expect(
      importAccountQuestionWords(
        q.key.name,
        q.lines,
        q.among.length,
        learned: q.learned,
      ),
      '檔案裡的「現金」（1 行）先前匯入的幾行記在帳本的不只一個帳戶，要記到哪一個？',
    );
    expect(_accountOf(_import(book, text, {q.key: 'n3'})), {'f3': 'n3'});
  });

  test('R129-5: read before, its lines booked in another currency, renamed '
      'since: asked, never one added unasked', () {
    // a:b0 is no account's id; its US\$ line booked by an earlier version
    // in the NT\$ 國泰; the US\$ account read in for it renamed since.
    final book = _book(
      const [
        Account('n0', '國泰改', AccountKind.bank, 0, currency: 'USD'),
        Account('k', '國泰', AccountKind.bank, 0),
      ],
      [_spent('f1', 'k', 1)],
    );
    const text =
        '$_head'
        '2026-10-01,支出,USD 1.00,國泰,飲食日常,f1,a:b0\n'
        '2026-10-02,支出,USD 2.00,國泰,飲食日常,f2,a:b0\n';
    final found = _import(book, text);
    final q = found.asking.single;
    expect(_ids(q), ['n0']);
    expect(q.lost, isTrue);
    expect(
      importAccountQuestionWords(
        q.key.name,
        q.lines,
        q.among.length,
        lost: q.lost,
        currency: q.key.currency,
      ),
      '檔案裡的「國泰」（1 行）先前匯入過，'
      '帳本裡卻沒有同名的美元帳戶（可能改了名稱，或舊版把那幾行記到了'
      '其他幣別的帳戶），要記到哪一個，還是新增一個？',
    );
    expect(found.accounts, isEmpty);
    expect(_accountOf(_import(book, text, {q.key: 'n0'})), {'f2': 'n0'});
  });

  test('review 129: a name of the book with a space after is the file\'s', () {
    final book = _book(const [Account('w1', '現金 ', AccountKind.cash, 0)]);
    const text = '${_head}2026-10-01,支出,1,現金,飲食日常,f1,w1\n';
    final found = _import(book, text);
    expect(found.asking, isEmpty);
    expect(_accountOf(found), {'f1': 'w1'});
  });
}
