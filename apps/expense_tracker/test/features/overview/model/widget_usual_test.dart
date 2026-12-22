import 'package:core/money/money.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/overview/model/widget_usual.dart';
import 'package:flutter_test/flutter_test.dart';

/// What 一鍵記 on the home screen lists.
void main() {
  Entry entry(String id, {String merchant = '早餐店', int amount = 65}) => Entry(
    id: id,
    date: DateTime.utc(2026, 10, 20),
    type: EntryType.expense,
    amount: amount,
    account: 'cash',
    category: '飲食',
    merchant: merchant,
    note: '不該出現的備註',
  );

  Map<String, Object?> face(List<Entry> usual, {bool amounts = true}) =>
      usualFace(usual, currencyOf: (_) => Currency.ntd, amounts: amounts);

  test('each with its shop and amount, and what is said once recorded', () {
    expect(face([entry('a')]), {
      'title': '一鍵記',
      'items': [
        {
          'entry': 'a',
          'name': '早餐店',
          'amount': '65',
          'say': '記 早餐店 65',
          'done': '記好了：早餐店 65',
        },
      ],
      'empty': '同一筆記過 3 次，就會列在這裡',
      'many': '記好了 %s 筆',
      'failed': '沒記到，打開 App 再記',
      'waiting': '打開 App 才會算進去',
      'undo': '復原',
    });
  });

  test('without amounts, none of them; without a shop, its category', () {
    expect(face([entry('a', merchant: '')], amounts: false)['items'], [
      {
        'entry': 'a',
        'name': '飲食',
        'amount': '',
        'say': '記 飲食',
        'done': '記好了：飲食',
      },
    ]);
  });

  test('four at most, and none when nothing is usual', () {
    final items = face([for (var i = 0; i < 6; i++) entry('$i')])['items']!;
    expect(
      [for (final item in items as List) (item as Map)['entry']],
      ['0', '1', '2', '3'],
    );
    expect(face(const [])['items'], isEmpty);
  });
}
