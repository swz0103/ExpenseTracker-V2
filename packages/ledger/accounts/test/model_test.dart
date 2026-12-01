import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:test/test.dart';

void main() {
  test('the model entry point gives the account', () {
    const a = Account('cash', '現金', AccountKind.cash, 0);
    expect((a.id, a.kind, a.foreign), ('cash', AccountKind.cash, false));
  });
}
