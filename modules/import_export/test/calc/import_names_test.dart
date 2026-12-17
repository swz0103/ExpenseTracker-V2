import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';

import '../support/fake_book.dart';

// COR-04, COR-05: a category holding ; or ；, and a tag holding 、, ; or
// ；, read back from an export as they were written.

final _categories = [
  Category('外食；聚餐', 'food', 1),
  Category('飲食日常', 'food', 1),
  Category('a;b', 'food', 1),
  Category(feeCategory, 'other', 1),
  Category(otherIncomeCategory, 'income', 1, income: true),
];

Entry _spent(
  String id,
  int amount, {
  String category = '飲食日常',
  List<(String, int)> parts = const [],
  List<String> tags = const [],
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, 3),
  type: EntryType.expense,
  amount: amount,
  account: 'cash',
  category: category,
  parts: parts,
  tags: tags,
);

void main() {
  test('an export of such names reads back as it was', () {
    final book = FakeBook(
      categories: _categories,
      entries: [
        _spent(
          'e1',
          300,
          category: '外食；聚餐',
          parts: const [('外食；聚餐', 200), ('飲食日常', 100)],
        ),
        _spent('e2', 120, category: '外食；聚餐'),
        _spent(
          'e3',
          90,
          category: 'a;b',
          parts: const [('a;b', 40), ('外食；聚餐', 50)],
        ),
        _spent('e4', 80, tags: const ['台北、高雄', '出差']),
        _spent('e5', 70, tags: const ['早;午']),
        _spent('e6', 60, tags: const ['a；b', r'c\d']),
      ],
    );
    final text = toCsv(book.account, book.entries);
    final found = importCsv(
      FakeBook(categories: _categories),
      text,
      fallback: 'cash',
    );
    expect(found.problems, isEmpty);
    // No category made of a part of a name.
    expect(found.categories, isEmpty);
    expect(
      [for (final e in found.entries) '${(e.id, e.category, e.parts, e.tags)}'],
      [for (final e in book.entries) '${(e.id, e.category, e.parts, e.tags)}'],
    );
  });

  test('a file of before, a split of a name holding ；, is that split', () {
    const text =
        '日期,類型,金額,帳戶,分類\n'
        '2026-10-03,支出,300,現金,外食；聚餐=200;飲食日常=100\n';
    final found = importCsv(
      FakeBook(categories: _categories),
      text,
      fallback: 'cash',
    );
    expect(found.categories, isEmpty);
    expect(found.entries.single.parts, [('外食；聚餐', 200), ('飲食日常', 100)]);
  });
}
