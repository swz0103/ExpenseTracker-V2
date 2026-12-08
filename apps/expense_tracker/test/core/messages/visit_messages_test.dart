import 'package:expense_tracker/src/core/messages/visit_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('review 97, R97-3: a merchant\'s card says its visits, or that none '
      'has been yet', () {
    final today = DateTime.utc(2026, 10, 4);
    expect(
      visitsLine(
        today: today,
        latest: DateTime.utc(2026, 10, 3),
        first: DateTime.utc(2025, 1, 9),
        next: DateTime.utc(2026, 10, 20),
      ),
      '最近 10/3 · 第一次 2025/1/9',
    );
    expect(
      visitsLine(today: today, next: DateTime.utc(2026, 10, 20)),
      '還沒去過 · 預定 10/20',
    );
    // Another year's day says its year (review 100, R100-6).
    expect(
      visitsLine(today: today, next: DateTime.utc(2027, 1, 5)),
      '還沒去過 · 預定 2027/1/5',
    );
    expect(visitsLine(today: today), '還沒去過');
    // The latest visit of another year says its year (review 105, R105-6).
    expect(
      visitsLine(
        today: today,
        latest: DateTime.utc(2025, 12, 20),
        first: DateTime.utc(2024, 3, 1),
      ),
      '最近 2025/12/20 · 第一次 2024/3/1',
    );
  });
}
