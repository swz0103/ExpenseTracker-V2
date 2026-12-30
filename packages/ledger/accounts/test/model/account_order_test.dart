import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:test/test.dart';

Account _account(String id, AccountKind kind, {int? place}) =>
    Account(id, id, kind, 0, place: place);

List<String> _ids(List<Account> accounts) => [for (final a in accounts) a.id];

void main() {
  final open = [
    _account('card', AccountKind.card),
    _account('bank1', AccountKind.bank),
    _account('loan', AccountKind.loan),
    _account('cash', AccountKind.cash),
    _account('bank2', AccountKind.bank),
    _account('friend', AccountKind.receivable),
    _account('pay', AccountKind.wallet),
  ];

  test('by kind: 現金, 支付, 銀行, 卡, each in the book\'s order; loans and '
      'money lent are not on 帳戶', () {
    const kinds = ['cash', 'pay', 'bank1', 'bank2', 'card'];
    expect(_ids(accountsByKind(open)), kinds);
    expect(_ids(walletOrder(open)), kinds);
  });

  test('those placed come first in their places, whatever their kind', () {
    final placed = [
      ...open,
      _account('second', AccountKind.cash, place: 2),
      _account('first', AccountKind.card, place: 0),
    ];
    expect(_ids(walletOrder(placed)), [
      'first',
      'second',
      'cash',
      'pay',
      'bank1',
      'bank2',
      'card',
    ]);
    expect(_ids(accountsByKind(placed)).first, 'cash');
    // Ahead already by its kind, and still ahead.
    final cash = _account('cash', AccountKind.cash, place: 0);
    final bank = _account('bank', AccountKind.bank);
    expect(_ids(walletOrder([bank, cash])), ['cash', 'bank']);
  });

  test('two in one place, and the many not placed, stay as their kinds go', () {
    final wallet = [
      for (var i = 0; i < 40; i++) ...[
        _account('card$i', AccountKind.card, place: i.isEven ? 7 : null),
        _account('cash$i', AccountKind.cash, place: i.isOdd ? 7 : null),
      ],
    ];
    expect(_ids(walletOrder(wallet)), [
      for (var i = 1; i < 40; i += 2) 'cash$i',
      for (var i = 0; i < 40; i += 2) 'card$i',
      for (var i = 0; i < 40; i += 2) 'cash$i',
      for (var i = 1; i < 40; i += 2) 'card$i',
    ]);
  });

  test('by worth and by last use, the most and the latest first; alike or '
      'never used stay as they were', () {
    final listed = accountsByKind(open);
    const worth = {'bank2': 900, 'card': -50, 'cash': 10, 'pay': 10};
    expect(_ids(accountsByWorth(listed, (a) => worth[a.id] ?? 0)), [
      'bank2',
      'cash',
      'pay',
      'bank1',
      'card',
    ]);
    expect(
      _ids(
        accountsByLastUse(listed, {
          'card': DateTime.utc(2026, 9, 2),
          'bank1': DateTime.utc(2026, 9, 1),
        }),
      ),
      ['card', 'bank1', 'cash', 'pay', 'bank2'],
    );
  });
}
