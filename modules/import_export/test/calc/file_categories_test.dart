import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart' show Category;
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/file_categories.dart';

import '../support/fake_book.dart';

void main() {
  late FileCategories categories;
  setUp(() => categories = FileCategories(FakeBook()));

  String spending(String name) => categories.named(name, income: false);
  String income(String name) => categories.named(name, income: true);

  test('one of the book is that one, nothing made', () {
    expect(spending('飲食日常'), '飲食日常');
    expect(income('薪資收入'), '薪資收入');
    expect(categories.made, isEmpty);
  });

  test('no name goes to the side\'s 其他', () {
    expect(spending(''), feeCategory);
    expect(income(''), otherIncomeCategory);
  });

  test('a name of the other side goes to the side\'s 其他', () {
    expect(income('飲食日常'), otherIncomeCategory);
    expect(spending('薪資收入'), feeCategory);
  });

  group('in a book that calls its 其他支出 and 其他收入 otherwise', () {
    final renamed = [
      Category('飲食日常', 'food', 1),
      Category('雜項', 'other', 1, standsFor: const ['其他支出']),
      Category('外快', 'income', 1, income: true, standsFor: const ['其他收入']),
    ];

    test('no name, one of the other side, and the old name itself go to the '
        'one standing for it', () {
      final categories = FileCategories(FakeBook(categories: renamed));
      for (final name in ['', '外快', '其他支出', '其他收入']) {
        expect(categories.named(name, income: false), '雜項', reason: name);
      }
      for (final name in ['', '雜項', '其他支出', '其他收入']) {
        expect(categories.named(name, income: true), '外快', reason: name);
      }
      expect(categories.made, isEmpty);
    });

    test('one so called again is that one', () {
      final categories = FileCategories(
        FakeBook(categories: [...renamed, Category('其他支出', 'other', 1)]),
      );
      expect(categories.named('其他支出', income: false), '其他支出');
      expect(categories.named('', income: false), '其他支出');
    });
  });

  test('a name the book keeps for itself is not made a category', () {
    expect(spending(investmentCategory), feeCategory);
    expect(categories.made, isEmpty);
  });

  test('a new name is made once, whatever its capitals', () {
    expect(spending('CoffeeT'), 'CoffeeT');
    expect(spending('coffeet'), 'CoffeeT');
    expect(spending('CoffeeT'), 'CoffeeT');
    expect(
      [for (final c in categories.made) (c.name, c.income)],
      [('CoffeeT', false)],
    );
  });

  test('those made take colours in turn', () {
    spending('寵物');
    income('獎金');
    expect([for (final c in categories.made) c.name], ['寵物', '獎金']);
    expect({for (final c in categories.made) c.color}, hasLength(2));
  });
}
