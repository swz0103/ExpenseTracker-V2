import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';

/// The demo ledger on 2 October, with a September that gives 月結回顧 every
/// one of its cards: lunches enough to tell what one costs, a coffee shop
/// gone to again and again, and one large purchase.
Ledger recapLedger() {
  final ledger = demoLedger(today: DateTime.utc(2026, 10, 2));
  var serial = 0;
  Entry spent(
    int day,
    int amount,
    String category,
    String note, [
    String merchant = '',
  ]) => Entry(
    id: 'recap-${++serial}',
    date: DateTime.utc(2026, 9, day),
    type: EntryType.expense,
    amount: amount,
    account: 'cash',
    category: category,
    note: note,
    merchant: merchant,
  );
  ledger.entryCommands.addAll([
    for (final (day, amount) in const [
      (1, 130),
      (2, 145),
      (3, 120),
      (7, 150),
      (8, 135),
      (9, 140),
      (15, 125),
      (16, 155),
      (22, 130),
      (23, 145),
    ])
      spent(day, amount, starterFood, '午餐'),
    for (final (day, amount) in const [
      (5, 165),
      (6, 150),
      (12, 180),
      (13, 165),
      (17, 95),
      (19, 210),
      (20, 165),
    ])
      spent(day, amount, starterFood, '咖啡', '星巴克'),
    spent(11, 268, starterShopping, '日用品', '全聯福利中心'),
    spent(24, 6990, starterShopping, '除濕機', '燦坤'),
  ]);
  return ledger;
}
