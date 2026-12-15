import 'package:kernel/kernel.dart';
import 'package:test/test.dart';

import '../support/book.dart';

void main() {
  test('which classes are on the balance sheet, which are flows', () {
    expect(
      [for (final c in AccountClass.values) c.isBalanceSheet],
      [true, true, false, false, false],
    );
    expect(
      [for (final c in AccountClass.values) c.isFlow],
      [false, false, false, true, true],
    );
  });

  test('an account counts everywhere unless it says not', () {
    const a = LedgerAccount(
      id: bank,
      cls: AccountClass.asset,
      name: 'bank',
      owner: owner,
    );
    expect((a.inNetWorth, a.inFlowReports, a.tag), (true, true, ''));
    expect((a.currency, a.commodity, a.parent), (null, null, null));
  });

  test('the tree finds accounts by id, class, tag and owner', () {
    final t = tree();
    expect(t[bank]!.name, 'bank');
    expect(t[const AccountId('none')], isNull);
    expect(
      [for (final a in t.where(cls: AccountClass.asset)) a.id],
      [bank, cash, dollars, jar],
    );
    expect(t.where(tag: 'x'), isEmpty);
    expect(t.where(owner: const OwnerId('other')), isEmpty);
    expect(t.all.length, 6);
    t.put(
      const LedgerAccount(
        id: bank,
        cls: AccountClass.asset,
        name: 'renamed',
        owner: owner,
        tag: 'x',
      ),
    );
    expect(t[bank]!.name, 'renamed');
    expect([for (final a in t.where(tag: 'x')) a.id], [bank]);
  });

  test('the tree counts the puts that change it, not the same account put '
      'again (review 144 R144-5)', () {
    final t = tree();
    final before = t.changes;
    const same = LedgerAccount(
      id: bank,
      cls: AccountClass.asset,
      name: 'bank',
      owner: owner,
      currency: twd,
    );
    t.put(same);
    expect(t.changes, before);
    t.put(
      const LedgerAccount(
        id: bank,
        cls: AccountClass.asset,
        name: '銀行',
        owner: owner,
        currency: twd,
      ),
    );
    expect(t.changes, before + 1);
    expect(t[bank]!.name, '銀行');
    t.put(
      const LedgerAccount(
        id: AccountId('new'),
        cls: AccountClass.asset,
        name: 'new',
        owner: owner,
      ),
    );
    expect(t.changes, before + 2);
  });

  test('two accounts of the same values are equal', () {
    LedgerAccount a(String name) => LedgerAccount(
      id: food,
      cls: AccountClass.expense,
      name: name,
      owner: owner,
      inFlowReports: false,
    );
    expect(a('x'), a('x'));
    expect(a('x').hashCode, a('x').hashCode);
    expect(a('x'), isNot(a('y')));
  });
}
