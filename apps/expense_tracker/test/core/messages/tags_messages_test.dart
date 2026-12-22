import 'package:expense_tracker/src/core/messages/tags_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the months a tag ran over, with a year only where it is not the '
      'page\'s', () {
    String months(DateTime from, DateTime to) =>
        TagsWords.months(from, to, year: 2026);
    final sep = DateTime.utc(2026, 9, 2);
    expect(months(sep, DateTime.utc(2026, 9, 30)), '9 月');
    expect(months(DateTime.utc(2026, 8, 9), sep), '8–9 月');
    expect(months(DateTime.utc(2025, 12, 31), sep), '2025/12 起');
    // Another year's, found by search.
    final aug = DateTime.utc(2025, 8, 2);
    expect(months(aug, DateTime.utc(2025, 8, 9)), '2025/8');
    expect(months(aug, DateTime.utc(2025, 9, 1)), '2025/8–9 月');
  });

  test('the page is named for both, and a past year\'s tags for it', () {
    expect(TagsWords.title, '標籤與商家');
    expect(TagsWords.tagsOf(null), '標籤');
    expect(TagsWords.tagsOf(2025), '2025 年的標籤');
  });
}
