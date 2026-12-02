import 'package:ledger_accounts/billing.dart';
import 'package:test/test.dart';

void main() {
  test('the billing entry point gives the policy and its days', () {
    const BillingDays days = (closing: 25, due: 10);
    expect(days.closing, 25);
    expect(BillingPolicy, isNotNull);
  });
}
