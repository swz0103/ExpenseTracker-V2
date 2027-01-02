import 'package:expense_tracker/src/core/ledger/commands/fee_filing.dart';
import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/repositories/category_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/entry_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/trash_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Entry transfer(String id, {int fee = 15, String? feeAs}) => Entry(
    id: id,
    date: DateTime.utc(2026, 9, 2),
    type: EntryType.transfer,
    amount: 300,
    account: 'bank',
    to: 'cash',
    category: transferCategory,
    fee: fee,
    feeAs: feeAs,
  );

  late EntryRepository entries;
  late TrashRepository trash;
  late CategoryRepository categories;
  late FeeFiling fees;
  setUp(() {
    entries = EntryRepository([
      transfer('plain'),
      transfer('interest', feeAs: '利息'),
      transfer('none', fee: 0),
    ]);
    trash = TrashRepository([
      Trashed(transfer('gone'), DateTime.utc(2026, 9, 3)),
    ]);
    categories = CategoryRepository([
      Category(feeCategory, 'other', 1),
      Category('飲食', 'food', 1),
    ]);
    fees = FeeFiling(entries, trash, categories);
  });

  test('the fees follow a change that puts 其他支出 elsewhere, kept and in '
      'the trash', () {
    final was = [for (final e in entries.all) e];
    expect(fees.across(() => categories.rename(feeCategory, '雜項')), isTrue);
    expect([for (final e in entries.all) e.feeUnder], ['雜項', '利息', '其他支出']);
    expect(trash.all.single.entry.feeUnder, '雜項');
    expect(entries.all[1], same(was[1]), reason: 'it has one of its own');
    expect(entries.all[2], same(was[2]), reason: 'it has no fee');
  });

  test('any other change touches none', () {
    final was = [for (final e in entries.all) e];
    expect(fees.across(() => categories.rename('飲食', '餐費')), isFalse);
    for (final (i, e) in entries.all.indexed) {
      expect(e, same(was[i]));
    }
  });

  test('an entry whose fee alone went elsewhere, however often, is the one '
      'written; one changed is not', () {
    final was = entries.byId('plain')!;
    fees
      ..across(() => categories.rename(feeCategory, '雜項'))
      ..across(() => categories.rename('雜項', '零碎'));
    final now = entries.byId('plain')!;
    expect(now, isNot(same(was)));
    expect(FeeFiling.same(was, now), isTrue);
    expect(FeeFiling.same(now, now), isTrue);
    expect(FeeFiling.same(was, now.withAccount('cash')), isFalse);
    expect(FeeFiling.same(was, entries.byId('none')!), isFalse);
  });
}
