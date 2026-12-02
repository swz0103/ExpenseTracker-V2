import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/model/page_ids.dart';

void main() {
  test('定期交易 is opened from elsewhere by the module\'s own id', () {
    expect(RecurringPageIds.main, startsWith('recurring.'));
  });
}
