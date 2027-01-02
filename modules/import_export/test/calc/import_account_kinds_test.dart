import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';

// The kind of each account (帳戶種類, 轉入帳戶種類), written out where its
// name does not say it and read back for the accounts an import adds.

final _named = [
  Account('richart', '台新 Richart', AccountKind.bank, 0),
  Account('cube', 'CUBE', AccountKind.card, 0),
  Account('home', '青年安心成家', AccountKind.loan, 0),
  Account('amy', 'Amy', AccountKind.receivable, 0),
  Account('line', 'LINE', AccountKind.wallet, 0),
  Account('drawer', '抽屜', AccountKind.cash, 0),
];

/// What their names say already: no column for them.
final _plain = [
  Account('cash', '現金', AccountKind.cash, 0),
  Account('card', '國泰世華卡', AccountKind.card, 0),
  Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
];

Entry _spent(String id, String account, {int installments = 0}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, 3),
  type: EntryType.expense,
  amount: 1200,
  account: account,
  category: '飲食日常',
  installments: installments,
);

Entry _moved(String id, String from, String to) => TransferDrafts.between(
  id: id,
  date: DateTime.utc(2026, 10, 4),
  from: from,
  to: to,
  amount: 500,
);

String _export(List<Account> accounts, List<Entry> entries) =>
    toCsv(FakeBook(accounts: accounts).account, entries);

FakeBook _empty([List<Account> accounts = const []]) => FakeBook(
  accounts: [Account('wallet', '皮夾現金', AccountKind.cash, 0), ...accounts],
);

Import _read(
  FakeBook book,
  String text, {
  Map<AccountKey, String> answers = const {},
}) => importCsv(book, text, fallback: 'wallet', accounts: answers);

Map<String, AccountKind> _kinds(Import found) => {
  for (final a in found.accounts) a.name: a.kind,
};

List<String> _header(String text) =>
    text.split('\r\n').first.replaceFirst('\u{FEFF}', '').split(',');

void main() {
  test('a book read into an empty one keeps every account\'s kind, and the '
      'instalments a card is paid in', () {
    final found = _read(
      _empty(),
      _export(_named, [
        _spent('a', 'cube', installments: 12),
        _spent('b', 'drawer'),
        _moved('c', 'richart', 'amy'),
        _moved('d', 'richart', 'home'),
        _moved('e', 'richart', 'line'),
      ]),
    );
    expect(found.problems, isEmpty);
    expect(_kinds(found), {
      'CUBE': AccountKind.card,
      '抽屜': AccountKind.cash,
      '台新 Richart': AccountKind.bank,
      'Amy': AccountKind.receivable,
      '青年安心成家': AccountKind.loan,
      'LINE': AccountKind.wallet,
    });
    expect(found.entries.first.installments, 12);
  });

  test('accounts whose names say their kind have no column, and are read as '
      'they were', () {
    final text = _export(_plain, [_spent('a', 'card'), _spent('b', 'usd')]);
    expect(_header(text).last, '轉入帳戶編號');
    expect(_kinds(_read(_empty(), text)), {
      '國泰世華卡': AccountKind.card,
      '美元': AccountKind.bank,
    });
    // One that does not has every line say it.
    final said = _export(
      [..._plain, ..._named],
      [_spent('a', 'card'), _moved('b', 'cash', 'amy')],
    );
    expect(_header(said).skip(25), ['帳戶種類', '轉入帳戶種類']);
    expect(said, contains(',信用卡,'));
  });

  test('a file of names alone may say them too, in words it knows; others '
      'are told by the name', () {
    final found = _read(
      _empty(),
      '日期,類型,金額,帳戶,轉入帳戶,帳戶種類,轉入帳戶種類\n'
      '2026-10-03,支出,120,CUBE,,信用卡,\n'
      '2026-10-03,轉帳,120,富邦,Amy,銀行帳戶,代墊與應收\n'
      '2026-10-03,支出,120,我的錢包,,保險,\n',
    );
    expect(found.problems, isEmpty);
    expect(_kinds(found), {
      'CUBE': AccountKind.card,
      '富邦': AccountKind.bank,
      'Amy': AccountKind.receivable,
      '我的錢包': AccountKind.wallet,
    });
  });

  test('a file of a version before is told by its names alone', () {
    final found = _read(
      _empty(),
      '日期,類型,金額,帳戶,帳戶編號\n'
      '2026-10-03,支出,120,CUBE,cube\n'
      '2026-10-03,支出,120,房貸,home\n',
    );
    expect(_kinds(found), {'CUBE': AccountKind.bank, '房貸': AccountKind.loan});
  });

  test('an account of the book stays what it is, and one added in answer to '
      'a question takes the file\'s kind', () {
    final text = _export(_named, [_spent('a', 'cube')]);
    final own = Account('mine', 'CUBE', AccountKind.bank, 0);
    final held = _read(_empty([own]), text);
    expect(held.accounts, isEmpty);
    expect(held.entries.single.account, 'mine');

    final archived = own.copyWith(archived: true);
    final asked = _read(_empty([archived]), text).asking.single;
    final added = _read(
      _empty([archived]),
      text,
      answers: {asked.key: addAccountAnswer},
    );
    expect(_kinds(added), {'CUBE': AccountKind.card});
  });

  test('instalments on an account that is no card are said, and the other '
      'lines are read', () {
    final found = _read(
      _empty(),
      '日期,類型,金額,帳戶,分類,分期\n'
      '2026-11-01,支出,12000,CUBE,飲食日常,12\n'
      '2026-11-02,支出,300,CUBE,飲食日常,1\n',
    );
    expect(found.problems, [
      ImportLineWords.skipped(2, importInstallmentsWords('CUBE')),
    ]);
    expect(
      [for (final e in found.entries) (e.amount, e.installments)],
      [(300, 0)],
    );
  });
}
