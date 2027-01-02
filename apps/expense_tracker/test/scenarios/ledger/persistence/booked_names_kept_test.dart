import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

import '../../../support/fuzz/book_walk_checks.dart';
import '../../../support/state_fingerprint.dart' show diff;

/// What an app before `Category.standsFor` keeps under 其他支出 by that
/// name, in a book whose own is called otherwise: as the rows hold it,
/// and as they are written from then on.
void main() {
  late Directory folder;
  late EncryptedDatabase store;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('booked-names-');
    store = EncryptedDatabase.open(
      File('${folder.path}/ledger.db'),
      StorageKey.random(),
    );
  });
  tearDown(() {
    store.close();
    folder.deleteSync(recursive: true);
  });

  Future<Ledger> open() => SqlLedgerDataSource(
    store,
    clock: FixedClock(UtcInstant(DateTime.utc(2026, 9, 28, 4))),
  ).load();
  Map<String, Object?> row(String shelf, String id) =>
      jsonDecode(store.row(shelf, id)!.body) as Map<String, Object?>;
  List<String> rows() => [
    for (final r in store.rows()) '${r.seq} ${r.shelf}/${r.id} ${r.body}',
  ];
  Map<String, int> spent(Ledger l) => l.reportService.spendingBetween(
    DateTime.utc(2026, 9),
    DateTime.utc(2026, 9, 28),
  );
  void rename(Ledger l, String from, String to) => l.categoryCommands
      .updateCategory(from, l.category(from).copyWith(name: to));

  /// A book whose 其他支出 was called 雜項 and that such an app then wrote in:
  /// a purchase, one split, one deleted, an adjustment of before its
  /// mark, a fee, and a recurring item, each under the name alone.
  Future<Ledger> writtenIn() async {
    final l = await open();
    rename(l, '其他支出', '雜項');
    l.entryCommands.add(
      Entry(
        id: 'fee',
        date: DateTime.utc(2026, 9, 2),
        type: EntryType.transfer,
        amount: 1000,
        account: l.accounts.all.first.id,
        to: l.accounts.all.last.id,
        category: transferCategory,
        fee: 15,
      ),
    );
    await l.settled;
    final cash = l.accounts.all.first.id;
    Map<String, Object?> entry(
      String id,
      int amount, [
      Map<String, Object?> more = const {},
    ]) => {
      'id': id,
      'date': '2026-09-04',
      'type': 'expense',
      'amount': amount,
      'account': cash,
      'category': '其他支出',
      '_v': 2,
      ...more,
    };
    store.write((w) {
      for (final (shelf, json) in [
        ('entry', entry('bought', 75)),
        (
          'entry',
          entry('split', 300, {
            'category': '飲食日常',
            'parts': [
              {'name': '其他支出', 'amount': 100},
              {'name': '飲食日常', 'amount': 200},
            ],
          }),
        ),
        ('entry', entry('found', 5000, {'note': '對帳調整'})),
        (
          'trash',
          {'id': 'gone', 'on': '2026-09-20', 'entry': entry('gone', 9)},
        ),
        (
          'recurring',
          {
            'id': 'monthly',
            'name': '月費',
            'amount': 40,
            'day': 9,
            'account': cash,
            'category': '其他支出',
            '_v': 2,
          },
        ),
      ]) {
        w.put(shelf, json['id']! as String, jsonEncode(json));
      }
    });
    return open();
  }

  test('only the category standing for a name has the field, and only while '
      'it does', () async {
    final l = await open();
    rename(l, '其他支出', '雜項');
    final id = l.category('雜項').id;
    await l.settled;
    expect(row('category', id)['standsFor'], ['其他支出']);
    Iterable<Object?> fields() => [
      for (final r in store.rows(shelf: 'category'))
        ?(jsonDecode(r.body) as Map<String, Object?>)['standsFor'],
    ];
    expect(fields(), hasLength(1));
    final undo =
        (l.categoryCommands.mergeCategory('雜項', '飲食日常') as Merged).undo;
    await l.settled;
    expect(row('category', l.category('飲食日常').id)['standsFor'], ['其他支出']);
    expect(fields(), hasLength(1));
    undo();
    await l.settled;
    expect(row('category', id)['standsFor'], ['其他支出']);
    expect(fields(), hasLength(1));
    rename(l, '雜項', '其他支出');
    await l.settled;
    expect(fields(), isEmpty);
  });

  test('what was kept by the name alone is under it, and opening writes '
      'nothing', () async {
    final l = await writtenIn();
    final before = rows();
    await open();
    expect(rows(), before);
    expect(spent(l), {'雜項': 190, '飲食日常': 200});
    expect(l.trash.all.single.entry.category, '雜項');
    expect(l.recurring.byId('monthly')!.category, '雜項');
    expect(l.entries.byId('found')!.isReconciliation, isTrue);
  });

  for (final (what, change) in <(String, void Function(Ledger))>[
    (
      'a new 其他支出 is made',
      (l) =>
          l.categoryCommands.addCategory(Category('其他支出', 'other', 0xFF111111)),
    ),
    (
      'an import brings a 其他支出',
      (l) => l.entryCommands.addAll(
        const [],
        categories: [Category('其他支出', 'other', 0xFF111111)],
      ),
    ),
    ('it is called 其他支出 again', (l) => rename(l, '雜項', '其他支出')),
    ('it is renamed on', (l) => rename(l, '雜項', '零碎')),
    (
      'it is merged into another',
      (l) => l.categoryCommands.mergeCategory('雜項', '飲食日常'),
    ),
    (
      'it is merged into another and back',
      (l) => (l.categoryCommands.mergeCategory('雜項', '飲食日常') as Merged).undo(),
    ),
  ]) {
    test('what was kept by the name alone stays where it was shown when '
        '$what, in the book in use as in the one opened again', () async {
      final l = await writtenIn();
      change(l);
      await l.settled;
      expect(l.problem.value, isNull);
      // One more change, of a record named by the name alone till now.
      final bought = l.entries.byId('bought')!;
      l.entryCommands.replace(bought.withLabels(merchant: '小七'));
      await l.settled;
      final reopened = await open();
      expect(
        diff(wholeState(l), wholeState(reopened), an: 'in use', bn: 'reopened'),
        isNull,
      );
      expect(reopened.entries.byId('found')!.isReconciliation, isTrue);
      expect(namedAndGone(reopened), isEmpty);
    });
  }
}
