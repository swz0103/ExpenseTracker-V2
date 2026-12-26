import 'package:expense_tracker/src/core/messages/search_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a pill counts to 999, and past it says so', () {
    expect(SearchWords.pill(SearchWords.records, 0), '紀錄 0');
    expect(SearchWords.pill(SearchWords.records, 999), '紀錄 999');
    expect(SearchWords.pill(SearchWords.records, 12345), '紀錄 999+');
  });

  test('a day is read with its year when it is not this year', () {
    final today = DateTime.utc(2026, 10, 4);
    expect(
      SearchWords.day(DateTime.utc(2026, 9, 1), today: today),
      '9 月 1 日 週二',
    );
    expect(
      SearchWords.day(DateTime.utc(2025, 9, 1), today: today),
      '2025 年 9 月 1 日',
    );
  });

  test('what was searched for is said back short', () {
    expect(SearchWords.nothing('早餐'), contains('「早餐」'));
    expect(SearchWords.brief('一二三四五六七八九十'), '一二三四五六七八九十');
    expect(SearchWords.brief('一二三四五六七八九十百'), '一二三四五六七八九十…');
  });
}
