import 'package:expense_tracker/src/features/tags/model/name_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names are read as the other searches read them', () {
    expect(namesHolding('臺灣', ['台灣中油', '星巴克']), ['台灣中油']);
    expect(namesHolding('ＭＯＭＯ', ['momo購物網']), ['momo購物網']);
    expect(namesHolding('  ', ['星巴克']), isEmpty);
  });

  test('a # is a tag\'s look but part of a merchant\'s name', () {
    expect(namesHolding('#旅', ['旅行'], tags: true), ['旅行']);
    expect(namesHolding('#', ['旅行'], tags: true), isEmpty);
    expect(namesHolding('#1', ['#1 咖啡', '1號店']), ['#1 咖啡']);
  });
}
