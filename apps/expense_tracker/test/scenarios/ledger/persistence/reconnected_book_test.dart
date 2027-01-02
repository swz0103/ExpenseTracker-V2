import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/app/review_list.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

import '../../../support/fuzz/book_walk_checks.dart';

/// Keeps the row of the category called otherwise, in its own way.
typedef Look = void Function(RowWriter w, Map<String, Object?> row);

void asRenamed(RowWriter w, Map<String, Object?> row) =>
    w.put('category', row['id']! as String, jsonEncode(row));

/// A book whose 其他支出 was called 雜項 by a version that did not keep
/// what a category stands for, as this one opens it: what is under the
/// old name is under 雜項, the file written only once the person was
/// told, and then that one category.
void main() {
  late Directory folder;
  late EncryptedDatabase store;
  late SqlLedgerDataSource source;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('reconnected-');
    store = EncryptedDatabase.open(
      File('${folder.path}/ledger.db'),
      StorageKey.random(),
    );
  });
  tearDown(() {
    store.close();
    folder.deleteSync(recursive: true);
  });

  Future<Ledger> open([EncryptedDatabase? from]) =>
      (source = SqlLedgerDataSource(
        from ?? store,
        clock: FixedClock(UtcInstant(DateTime.utc(2026, 9, 28, 4))),
      )).load();
  List<String> rows([EncryptedDatabase? of]) => [
    for (final r in (of ?? store).rows())
      '${r.seq} ${r.shelf}/${r.id} ${r.body}',
  ];
  Map<String, int> spent(Ledger l) => l.reportService.spendingBetween(
    DateTime.utc(2026, 9),
    DateTime.utc(2026, 9, 28),
  );
  List<String> loose(Ledger l) => [
    for (final c in ReviewList.of(l).loose) c.name,
  ];

  /// Such a book: a purchase of 300 under 雜項 by its id, one of 75 under
  /// the old name alone, a fee of 15; the category's row kept by [look],
  /// [more] spending items beside them.
  Future<void> write({Look look = asRenamed, int more = 0}) async {
    final l = await open();
    final cash = l.accounts.all.first.id;
    Entry spending(String id, int amount, String category) => Entry(
      id: id,
      date: DateTime.utc(2026, 9, 4),
      type: EntryType.expense,
      amount: amount,
      account: cash,
      category: category,
    );
    l.entryCommands
      ..add(spending('before', 300, '其他支出'))
      ..add(
        Entry(
          id: 'fee',
          date: DateTime.utc(2026, 9, 2),
          type: EntryType.transfer,
          amount: 1000,
          account: cash,
          to: l.accounts.all.last.id,
          category: transferCategory,
          fee: 15,
        ),
      );
    await l.settled;
    final id = l.category('其他支出').id;
    final row = jsonDecode(store.row('category', id)!.body) as Map;
    final renamed = {...row.cast<String, Object?>(), 'name': '雜項'};
    store.write((w) {
      look(w, renamed);
      for (final (id, amount) in [
        ('stray', 75),
        for (var i = 0; i < more; i++) ('more$i', 1),
      ]) {
        final json = {
          'id': id,
          'date': '2026-09-05',
          'type': 'expense',
          'amount': amount,
          'account': cash,
          'category': '其他支出',
          '_v': 2,
        };
        w.put('entry', id, jsonEncode(json));
      }
    });
  }

  for (final more in [0, 2500]) {
    test('what was under the old name is under the new, told and then kept as '
        'that category alone, with $more more', () async {
      await write(more: more);
      final before = rows();
      var l = await open();
      final id = l.category('雜項').id;
      expect(source.reconnected, [
        (id: id, name: '其他支出', into: '雜項', records: 2 + more),
      ]);
      expect(spent(l), {'雜項': 390 + more});
      expect(loose(l), isEmpty);
      await l.settled;
      expect(rows(), before, reason: 'nothing kept before it is told');

      // The app stopped before it was told: found and told again.
      l = await open();
      expect(source.reconnected, hasLength(1));
      l.categoryCommands.keepStanding({id});
      await l.settled;
      expect(l.problem.value, isNull);
      final after = rows();
      expect(
        [
          for (final (i, row) in after.indexed)
            if (row != before[i]) store.rows()[i].id,
        ],
        [id],
      );
      expect(after, hasLength(before.length));
      final kept = jsonDecode(store.row('category', id)!.body) as Map;
      expect(kept['standsFor'], ['其他支出']);

      // Kept: told no more, and as it was, whatever it looks like.
      l = await open();
      expect(source.reconnected, isEmpty);
      expect(spent(l), {'雜項': 390 + more});
      l.categoryCommands.updateCategory('雜項', Category('零碎', 'bag', 1));
      await l.settled;
      l = await open();
      expect(spent(l), {'零碎': 390 + more});
      expect(namedAndGone(l), isEmpty);
    });
  }

  for (final (what, look) in <(String, Look)>[
    ('was deleted', (w, row) => w.drop('category', row['id']! as String)),
    (
      'was given another icon',
      (w, row) => asRenamed(w, {...row, 'icon': 'bag'}),
    ),
    (
      'was given another colour',
      (w, row) => asRenamed(w, {...row, 'color': 0xFF5B8DB0}),
    ),
    (
      'could be either of two',
      (w, row) {
        asRenamed(w, row);
        // Made in the same moment, in the place of one beside it.
        final id = row['id']! as String;
        final twin = '${id.substring(0, 35)}${id.endsWith('0') ? 1 : 0}';
        final beside = store.row('category', id)!.seq - 1;
        w
          ..drop('category', store.rows().firstWhere((r) => r.seq == beside).id)
          ..putAt(
            'category',
            twin,
            jsonEncode({...row, 'id': twin, 'name': '零碎'}),
            beside,
          );
      },
    ),
  ]) {
    test('a book whose 其他支出 $what is left byte for byte, and what is under '
        'the old name is listed', () async {
      await write(look: look);
      final before = rows();
      final l = await open();
      expect(source.reconnected, isEmpty);
      expect(spent(l)['其他支出'], greaterThanOrEqualTo(90));
      expect(loose(l), ['其他支出']);
      await l.settled;
      await source.folding;
      await source.journalLetGo;
      expect(rows(), before);
    });
  }

  test('a backup of such a book is checked and restored as it is; the book '
      'restored is told of as it opens', () async {
    await write();
    final codec = KeyringCodec(minimumPassword: 6);
    final keys = (await codec.create('correct horse battery')).unlocked;
    final file = File('${folder.path}/book.etbk');
    await LedgerBackup.write(
      store: store,
      keys: keys,
      file: file,
      backupId: 'b',
      createdAt: DateTime.utc(2026, 9, 28),
      files: const {},
    );
    final into = EncryptedDatabase.open(
      File('${folder.path}/restored.db'),
      StorageKey.random(),
    );
    addTearDown(into.close);
    await LedgerBackup.restore(
      file: file,
      keys: keys,
      into: into,
      accept: SqlLedgerDataSource.check,
      onFile: (_, _) async {},
    );
    String content(EncryptedDatabase of) =>
        [for (final r in of.rows()) '${r.shelf}/${r.id} ${r.body}'].join('\n');
    expect(content(into), content(store));
    final l = await open(into);
    expect(source.reconnected.single.records, 2);
    expect(spent(l), {'雜項': 390});
    await l.settled;
    expect(content(into), content(store));
  });
}
