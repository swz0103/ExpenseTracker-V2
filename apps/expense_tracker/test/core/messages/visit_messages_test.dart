import 'package:expense_tracker/src/core/messages/visit_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('review 97, R97-3: a merchant\'s card says its visits, or that none '
      'has been yet', () {
    expect(
      visitsLine(
        latest: DateTime.utc(2026, 10, 3),
        first: DateTime.utc(2025, 1, 9),
        next: DateTime.utc(2026, 10, 20),
      ),
      '最近 10/3 · 第一次 2025/1/9',
    );
    expect(visitsLine(next: DateTime.utc(2026, 10, 20)), '還沒去過 · 預定 10/20');
    expect(visitsLine(), '還沒去過');
  });
}
