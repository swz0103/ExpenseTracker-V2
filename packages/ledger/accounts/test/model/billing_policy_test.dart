import 'package:ledger_accounts/billing.dart';
import 'package:ledger_accounts/model/account.dart';
import 'package:ledger_entries/model.dart' show AccountKind, Entry, EntryType;
import 'package:test/test.dart';

/// A policy as plain as can be: March's statement runs the whole month
/// and is due on 10 April, and nothing is split.
final class _March implements BillingPolicy {
  @override
  BillingDays billingDays(Account card, {DateTime? close}) =>
      (closing: 31, due: 10);

  @override
  (DateTime, DateTime, DateTime) statementOf(Account card, DateTime day) => (
    DateTime.utc(2026, 3, 1),
    DateTime.utc(2026, 3, 31),
    DateTime.utc(2026, 4, 10),
  );

  @override
  (DateTime, DateTime, DateTime) closedBy(Account card, DateTime day) =>
      statementOf(card, day);

  @override
  List<int> instalments(int total, int count) => [total];

  @override
  int billedPeriods(Account card, Entry e, DateTime at) => 1;

  @override
  int billed(Account card, Entry e, DateTime at) => e.amount;
}

void main() {
  test('a policy answers each question a reader asks of a card', () {
    const card = Account('card', '卡', AccountKind.card, 0);
    final BillingPolicy policy = _March();
    final day = DateTime.utc(2026, 3, 5);
    final e = Entry(
      id: 'e',
      date: day,
      type: EntryType.expense,
      amount: 300,
      account: 'card',
    );
    expect(policy.billingDays(card), (closing: 31, due: 10));
    expect(policy.statementOf(card, day).$3, DateTime.utc(2026, 4, 10));
    expect(policy.closedBy(card, day).$2, DateTime.utc(2026, 3, 31));
    expect(policy.instalments(300, 1), [300]);
    expect(policy.billedPeriods(card, e, day), 1);
    expect(policy.billed(card, e, day), 300);
  });
}
