import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/recurring_json.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a recurring item reads back with the day 恢復 brought back', () {
    final item = Recurring(
      id: 'r',
      name: 'r',
      amount: 1,
      day: 5,
      account: 'bank',
      category: '居家',
      openFrom: DateTime.utc(2026, 6, 5),
    );
    final json = recurringToJson(item);
    expect(json['openFrom'], '2026-06-05');
    expect(recurringFromJson(json).openFrom, DateTime.utc(2026, 6, 5));
  });

  test('a recurring item keeps the days before its schedule changed; one '
      'never changed writes neither field', () {
    const plain = Recurring(
      id: 'r',
      name: 'r',
      amount: 1,
      day: 5,
      account: 'bank',
      category: '居家',
    );
    expect(
      recurringToJson(plain).keys
          .toSet()
          .intersection({'earlierDays', 'scheduledFrom'}),
      isEmpty,
    );
    final json = recurringToJson(
      plain.copyWith(
        earlierDays: {DateTime.utc(2026, 12, 10), DateTime.utc(2026, 11, 10)},
        scheduledFrom: DateTime.utc(2027, 1, 1),
      ),
    );
    expect(json['earlierDays'], ['2026-11-10', '2026-12-10']);
    expect(json['scheduledFrom'], '2027-01-01');
    final read = recurringFromJson(json);
    expect(read.earlierDays, {
      DateTime.utc(2026, 11, 10),
      DateTime.utc(2026, 12, 10),
    });
    expect(read.scheduledFrom, DateTime.utc(2027, 1, 1));
  });
}
