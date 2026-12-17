import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_account_notes.dart';

void main() {
  test('review 129: a book\'s account is called by its name of no space '
      'before or after, as a file\'s cells are read', () {
    const spaced = Account('a', ' 現金 ', AccountKind.cash, 0);
    expect(accountNameOf(spaced), '現金');
    expect(
      accountsByName(const [spaced, Account('b', '現金', AccountKind.cash, 0)]),
      {'現金': hasLength(2)},
    );
  });

  test('R123-7: an id of an account\'s shape only is kept', () {
    expect(keepableAccountId('0190abcd-0000-7000-8000-000000000001'), isTrue);
    expect(keepableAccountId('cash_1'), isTrue);
    expect(keepableAccountId('a:b'), isFalse);
    expect(keepableAccountId('L' * 65), isFalse);
    expect(keepableAccountId(''), isFalse);
  });

  test('an account added: in the code named, else NT\$; a card in another '
      'currency a bank account', () {
    final card = addedAccount('c', '信用卡', null);
    expect((card.kind, card.currency), (AccountKind.card, homeCode));
    expect(card.closingDay, isNotNull);
    final foreign = addedAccount('d', '信用卡', 'USD');
    expect((foreign.kind, foreign.currency), (AccountKind.bank, 'USD'));
    expect(foreign.closingDay, isNull);
  });

  test('R118-6: NT\$ written or not is one question', () {
    expect(keyedCurrency(homeCode), isNull);
    expect(keyedCurrency(null), isNull);
    expect(keyedCurrency('USD'), 'USD');
  });
}
