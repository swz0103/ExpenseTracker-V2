import 'package:expense_tracker/src/features/tags/model/tag_years.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tags planned for a later year stand with this year\'s, first', () {
    final years = tagYears(const [
      (2027, ['滑雪']),
      (2026, ['旅行', '家用']),
      (2024, ['搬家']),
    ], thisYear: 2026);
    expect([for (final (year, _) in years) year], [2026, 2024]);
    expect(years.first.$2, ['滑雪', '旅行', '家用']);
    expect(years.last.$2, ['搬家']);
  });

  test('a book with no tag this year starts with its latest year', () {
    final years = tagYears(const [
      (2025, ['旅行']),
      (2024, ['搬家']),
    ], thisYear: 2026);
    expect([for (final (year, _) in years) year], [2025, 2024]);
    expect(tagYears(const [], thisYear: 2026), isEmpty);
  });
}
