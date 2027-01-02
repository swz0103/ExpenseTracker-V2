import 'package:expense_tracker/src/app/review_list.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../baseline/baseline_ledger.dart';
import '../../support/fuzz/book_walk_checks.dart';
import '../../support/fuzz/kept_book.dart';
import '../../support/state_fingerprint.dart' show diff;

/// What the app books under 其他支出 by itself goes under the category the
/// book keeps for it, whatever that is called by then, and the same once
/// the book is opened again from its file.
void main() {
  late KeptBook kept;
  late Ledger l;
  setUp(() async {
    kept = await KeptBook.begin(1);
    addTearDown(kept.end);
    l = kept.ledger;
    l.entryCommands.addAll([
      entryOf(
        'old',
        day(2026, 9, 1),
        EntryType.expense,
        100,
        'cash',
        category: feeCategory,
      ),
      Entry(
        id: 'fee',
        date: day(2026, 9, 2),
        type: EntryType.transfer,
        amount: 1000,
        account: 'bank',
        to: 'cash',
        category: transferCategory,
        fee: 15,
      ),
    ]);
  });

  void rename(String from, String to) => l.categoryCommands.updateCategory(
    from,
    l.category(from).copyWith(name: to),
  );
  Undo merge(String from, String into) =>
      (l.categoryCommands.mergeCategory(from, into) as Merged).undo;

  var booked = 0;

  /// Books 7 as the app does by itself, and expects each of [under] spent
  /// under its category and nothing under another, now and in the book
  /// opened again.
  Future<void> expectUnder(Map<String, int> under) async {
    l.entryCommands.add(
      entryOf(
        'by-itself${booked++}',
        day(2026, 9, 3),
        EntryType.expense,
        7,
        'cash',
        category: feeCategory,
      ),
    );
    Map<String, int> spent(Ledger l) =>
        l.reportService.spendingBetween(day(2026, 9, 1), day(2026, 9, 28));
    expect(spent(l), under);
    expect(ReviewList.of(l).loose, isEmpty);
    await kept.settle();
    final reopened = await kept.reopened();
    expect(spent(reopened), under, reason: 'opened again');
    expect(diff(wholeState(l), wholeState(reopened)), isNull);
  }

  group('renamed', () {
    test('once, twice and back', () async {
      rename('其他支出', '雜項');
      await expectUnder({'雜項': 122});
      rename('雜項', '零碎');
      await expectUnder({'零碎': 129});
      rename('零碎', '其他支出');
      await expectUnder({'其他支出': 136});
      expect(l.category('其他支出').standsFor, isEmpty);
    });

    test('and archived', () async {
      rename('其他支出', '雜項');
      final undo = l.categoryCommands.setArchived('雜項', archived: true)!;
      await expectUnder({'雜項': 122});
      undo();
      await expectUnder({'雜項': 129});
    });
  });

  group('a new 其他支出', () {
    test('made since has what is booked from then on and every fee; what was '
        'booked stays', () async {
      rename('其他支出', '雜項');
      await expectUnder({'雜項': 122});
      l.categoryCommands.addCategory(Category('其他支出', 'other', 0xFF1));
      await expectUnder({'雜項': 107, '其他支出': 22});
      // Renamed in its turn, it is the one from now on.
      rename('其他支出', '別的');
      await expectUnder({'雜項': 107, '別的': 29});
      rename('雜項', '其他支出');
      // Its old name given back to the first, which then has it all.
      await expectUnder({'其他支出': 129, '別的': 14});
    });

    test('brought by an import has them until the import is undone', () async {
      rename('其他支出', '雜項');
      final undo = l.entryCommands.addAll(
        [
          entryOf(
            'i1',
            day(2026, 9, 4),
            EntryType.expense,
            50,
            'cash',
            category: '其他支出',
          ),
        ],
        categories: [Category('其他支出', 'other', 0xFF1)],
      );
      expect(l.entries.byId('i1')!.category, '其他支出');
      expect(l.entries.byId('fee')!.feeUnder, '其他支出');
      undo();
      await expectUnder({'雜項': 122});
    });

    test(
      'brought by an import stays once something else is under it',
      () async {
        rename('其他支出', '雜項');
        final undo = l.entryCommands.addAll(
          const [],
          categories: [Category('其他支出', 'other', 0xFF1)],
        );
        await expectUnder({'雜項': 100, '其他支出': 22});
        undo();
        await expectUnder({'雜項': 100, '其他支出': 29});
      },
    );
  });

  group('merged', () {
    test('into another, which is renamed, archived and merged on', () async {
      merge('其他支出', '飲食日常');
      await expectUnder({'飲食日常': 122});
      rename('飲食日常', '餐費');
      l.categoryCommands.setArchived('餐費', archived: true);
      await expectUnder({'餐費': 129});
      merge('餐費', '居家生活');
      await expectUnder({'居家生活': 136});
    });

    test('and undone at once, or after the other was renamed', () async {
      merge('其他支出', '飲食日常')();
      await expectUnder({'其他支出': 122});
      expect(l.category('飲食日常').standsFor, isEmpty);
      final undo = merge('其他支出', '飲食日常');
      rename('飲食日常', '餐費');
      undo();
      // What the rename changed since stays with it, as in any merge.
      await expectUnder({'其他支出': 22, '餐費': 107});
      expect(l.category('餐費').standsFor, isEmpty);
    });

    test('renamed first, and undone after the other was merged on', () async {
      rename('其他支出', '雜項');
      final undo = merge('雜項', '飲食日常');
      merge('飲食日常', '居家生活');
      await expectUnder({'居家生活': 122});
      undo();
      // What the second merge moved stays there; what goes by the name
      // is under the one put back.
      await expectUnder({'居家生活': 107, '雜項': 22});
      expect(l.category('居家生活').standsFor, isEmpty);
    });

    test('renamed first, and undone after another took the name', () async {
      rename('其他支出', '雜項');
      final undo = merge('雜項', '飲食日常');
      l.categoryCommands.addCategory(Category('其他支出', 'other', 0xFF1));
      rename('其他支出', '別的');
      undo();
      await expectUnder({'雜項': 100, '別的': 22});
      expect(l.category('雜項').standsFor, isEmpty);
    });

    test('beside one renamed before, which has it again once undone', () async {
      rename('其他支出', '雜項');
      l.categoryCommands.addCategory(Category('其他支出', 'other', 0xFF1));
      final undo = merge('其他支出', '飲食日常');
      expect(l.category('雜項').standsFor, isEmpty);
      await expectUnder({'雜項': 100, '飲食日常': 22});
      undo();
      expect(l.category('雜項').standsFor, ['其他支出']);
      await expectUnder({'雜項': 100, '飲食日常': 7, '其他支出': 22});
    });

    test('into one an import brought, which the undo of the import leaves, '
        'though nothing is under it', () async {
      l.entryCommands.removeAll(['old']);
      l.entryCommands.discardTrashed(l.trash.all);
      final undo = l.entryCommands.addAll(
        const [],
        categories: [Category('匯入', 'other', 0xFF1)],
      );
      merge('其他支出', '匯入');
      undo();
      await expectUnder({'匯入': 22});
    });
  });

  test('an import whose transfer has a fee is taken back whole after a '
      'rename', () {
    final undo = l.entryCommands.addAll([
      Entry(
        id: 'i1',
        date: day(2026, 9, 2),
        type: EntryType.transfer,
        amount: 500,
        account: 'bank',
        to: 'cash',
        category: transferCategory,
        fee: 30,
      ),
    ]);
    rename('其他支出', '雜項');
    expect(l.entries.byId('i1')!.feeUnder, '雜項');
    undo();
    expect(l.entries.byId('i1'), isNull);
    expect(l.problem.value, isNull);
  });

  test('income and dividends go by their own names', () async {
    rename('其他收入', '外快');
    rename('股息收入', '配息');
    l.entryCommands.addAll([
      entryOf(
        'in',
        day(2026, 9, 5),
        EntryType.income,
        30,
        'bank',
        category: otherIncomeCategory,
      ),
      entryOf(
        'div',
        day(2026, 9, 5),
        EntryType.dividend,
        40,
        'bank',
        category: dividendCategory,
        holding: '0056',
      ),
    ]);
    await kept.settle();
    for (final book in [l, await kept.reopened()]) {
      expect(book.entries.byId('in')!.category, '外快');
      expect(book.entries.byId('div')!.category, '配息');
    }
  });
}
