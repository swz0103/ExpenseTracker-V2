import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/book_migrations.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/messages/problem_messages.dart';
import 'package:expense_tracker/src/core/ledger/persistence/quarantine.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

/// Opening a book: a row that cannot be read is set aside and never
/// written over; a field a later version added is kept when the
/// record is written again; opening writes no starting records
/// into a book opened before; notes of old deletions are let go.
void main() {
  late Directory directory;
  late File file;
  final key = StorageKey.random();
  var now = DateTime.utc(2026, 10, 4, 4);
  EncryptedDatabase? store;
  late SqlLedgerDataSource source;

  EncryptedDatabase open() {
    store?.close();
    return store = EncryptedDatabase.open(file, key);
  }

  Future<Ledger> load() {
    source = SqlLedgerDataSource(open(), clock: FixedClock(UtcInstant(now)));
    return source.load();
  }

  Map<String, Object?> row(String shelf, String id) =>
      jsonDecode(store!.row(shelf, id)!.body) as Map<String, Object?>;

  Map<String, Object?> entry(String id, {int amount = 100}) => {
    'id': id,
    'date': '2026-10-01',
    'type': 'expense',
    'amount': amount,
    'account': 'a1',
  };

  setUp(() {
    directory = Directory.systemTemp.createTempSync('opening-');
    file = File('${directory.path}/ledger.db');
    now = DateTime.utc(2026, 10, 4, 4);
  });

  tearDown(() {
    store?.close();
    store = null;
    directory.deleteSync(recursive: true);
  });

  group('a row that cannot be read', () {
    test('is set aside with why, and the rest of each kind opens', () async {
      await load();
      store!.write((w) {
        w.put(
          'account',
          'a1',
          jsonEncode({'id': 'a1', 'name': '現金', 'kind': 'cash', 'opening': 0}),
        );
        w.put('account', 'a2', jsonEncode({'id': 'a2', 'kind': 'cash'}));
        w.put('category', 'c9', '{"id":"c9","name":');
        w.put('entry', 'e1', jsonEncode(entry('e1')));
        w.put('entry', 'e2', jsonEncode({...entry('e2'), '_v': 7}));
        w.put('entry', 'e3', '[1,2]');
        w.put('trash', 'e4', jsonEncode({'on': '2026-10-03'}));
      });
      final ledger = await load();

      expect(ledger.entries.all.map((e) => e.id), ['e1']);
      expect(ledger.accounts.all.map((a) => a.id), contains('a1'));
      expect(ledger.accounts.all.map((a) => a.id), isNot(contains('a2')));
      expect(ledger.categories.all, hasLength(9));
      expect(ledger.trash.all, isEmpty);
      final aside = {for (final q in source.quarantined) q.key: q};
      expect(aside.keys.toSet(), {
        'account/a2',
        'category/c9',
        'entry/e2',
        'entry/e3',
        'trash/e4',
      });
      expect(aside['category/c9']!.reason, QuarantineReason.unreadable);
      expect(aside['entry/e3']!.reason, QuarantineReason.unreadable);
      expect(aside['entry/e2']!.reason, QuarantineReason.newer);
      expect(aside['entry/e2']!.version, 7);
      expect(aside['account/a2']!.reason, QuarantineReason.invalid);
      expect(aside['trash/e4']!.reason, QuarantineReason.invalid);
      // Every row is still kept exactly as it was.
      expect(store!.row('entry', 'e3')!.body, '[1,2]');
      expect(store!.row('category', 'c9')!.body, '{"id":"c9","name":');
    });

    test('categories each other\'s parents are set aside, and a '
        'backup holding them is refused', () async {
      await load();
      String category(String id, String name, String? parent) => jsonEncode({
        'id': id,
        'name': name,
        'icon': 'food',
        'color': 1,
        'parentId': ?parent,
      });
      store!.write((w) {
        w.put('category', 'ca', category('ca', '甲', 'cb'));
        w.put('category', 'cb', category('cb', '乙', 'ca'));
        w.put('category', 'cc', category('cc', '丙', 'ca'));
      });
      expect(
        () => SqlLedgerDataSource.checkRestored(store!),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'parent loop',
          ),
        ),
      );
      final ledger = await load();
      final names = ledger.categories.all.map((c) => c.name);
      expect(names, isNot(contains('甲')));
      expect(names, isNot(contains('乙')));
      // Under one set aside: at the top now, kept.
      expect(names, contains('丙'));
      final aside = {for (final q in source.quarantined) q.key: q};
      expect(aside.keys, containsAll(['category/ca', 'category/cb']));
      expect(aside['category/ca']!.reason, QuarantineReason.invalid);
      expect(aside.containsKey('category/cc'), isFalse);
      // Without the loop, the backup is a book.
      store!.write((w) => w.put('category', 'cb', category('cb', '乙', null)));
      SqlLedgerDataSource.checkRestored(store!);
    });

    test('is told without anything the person wrote in it', () async {
      await load();
      store!.write((w) {
        w.put(
          'entry',
          'e1',
          jsonEncode({...entry('e1'), 'amount': '4321', 'note': '祕密的午餐'}),
        );
      });
      await load();
      final detail = source.quarantined.single.detail;
      expect(detail, 'FormatException: Expected a whole number');
      expect(detail, isNot(contains('4321')));
      expect(detail, isNot(contains('祕密')));
    });

    test('is never written over, nor dropped as old trash', () async {
      var ledger = await load();
      final food = ledger.category('飲食日常').id;
      const newer = '{"categoryId":"%s","limit":1,"_v":99}';
      final budget = newer.replaceFirst('%s', food);
      store!.write((w) {
        w.put('budget', food, budget);
        // Put in the trash 40 days ago, by a later version.
        w.put(
          'trash',
          'old',
          jsonEncode({'on': '2026-08-25', 'entry': entry('old'), '_v': 99}),
        );
      });
      ledger = await load();
      expect(ledger.budgets.all, isEmpty);

      // The screens know no budget there: setting one would write over
      // the row set aside, so the change is refused and read back.
      ledger.budgetCommands.setBudget('飲食日常', 500);
      await ledger.settled;
      expect(
        ledger.problem.value,
        isA<KeepFailed>().having(
          (p) => (p.cause as DataSourceException).cause,
          'cause',
          isA<RowSetAside>(),
        ),
      );
      expect(describeProblem(ledger.problem.value!), '沒有存下：會蓋掉一筆讀不出來的資料');
      expect(store!.row('budget', food)!.body, budget);
      expect(store!.row('trash', 'old'), isNotNull);
    });

    test(
      'of a later version leaves the rest of the book open as usual',
      () async {
        await load();
        store!.write(
          (w) => w.setMeta(EncryptedDatabase.bookVersionKey, bookVersion + 5),
        );
        final ledger = await load();
        expect(ledger.accounts.all, hasLength(2));
        // Not taken back to this version's number.
        expect(store!.meta(EncryptedDatabase.bookVersionKey), bookVersion + 5);
      },
    );
  });

  group('a field this version does not know', () {
    test('is kept when its record is changed here', () async {
      var ledger = await load();
      final cash = ledger.accounts.all.first;
      store!.write((w) {
        w.put(
          'entry',
          'e1',
          jsonEncode({
            ...entry('e1'),
            'account': cash.id,
            'mood': 'happy',
            '_v': 2,
          }),
        );
        w.put(
          'account',
          cash.id,
          jsonEncode({
            'id': cash.id,
            'name': cash.name,
            'kind': 'cash',
            'opening': 0,
            'bankCode': '700',
          }),
        );
      });
      ledger = await load();
      final e1 = ledger.entries.byId('e1')!;
      ledger.entryCommands.replace(
        Entry(
          id: e1.id,
          date: e1.date,
          type: e1.type,
          amount: 250,
          account: e1.account,
        ),
      );
      ledger.accountCommands.updateAccount(
        ledger.accounts.all.first.copyWith(name: '錢包'),
      );
      await ledger.settled;
      expect(ledger.problem.value, isNull);
      expect(row('entry', 'e1')['amount'], 250);
      expect(row('entry', 'e1')['mood'], 'happy');
      expect(row('account', cash.id)['name'], '錢包');
      expect(row('account', cash.id)['bankCode'], '700');
    });

    test('goes with an entry to the trash and back', () async {
      var ledger = await load();
      final cash = ledger.accounts.all.first;
      store!.write((w) {
        w.put(
          'entry',
          'e1',
          jsonEncode({...entry('e1'), 'account': cash.id, 'mood': 'happy'}),
        );
      });
      ledger = await load();
      ledger.entryCommands.remove('e1');
      await ledger.settled;
      expect((row('trash', 'e1')['entry']! as Map)['mood'], 'happy');

      ledger = await load();
      ledger.entryCommands.restoreTrashed(ledger.trash.all.single);
      await ledger.settled;
      expect(row('entry', 'e1')['mood'], 'happy');
    });

    test(
      'a field it knows, left out as the default, is not brought back',
      () async {
        var ledger = await load();
        final cash = ledger.accounts.all.first;
        ledger.accountCommands.updateAccount(cash.copyWith(archived: true));
        await ledger.settled;
        expect(row('account', cash.id)['archived'], true);
        ledger = await load();
        ledger.accountCommands.updateAccount(
          ledger.accounts.byId(cash.id)!.copyWith(archived: false),
        );
        await ledger.settled;
        expect(row('account', cash.id).containsKey('archived'), isFalse);
      },
    );
  });

  group('while a category a later version wrote is set aside', () {
    late Category food;
    late String kept;

    /// A book with a purchase, half of it a part, a repayment's interest,
    /// a deleted purchase, a budget and a recurring item on 飲食日常, and a
    /// category under it; then 飲食日常 written by a later version.
    Future<Ledger> setAside() async {
      var ledger = await load();
      food = ledger.category(starterFood);
      final [cash, bank, ...] = [for (final a in ledger.accounts.all) a.id];
      Entry buy(String id, {List<(String, int)> parts = const []}) => Entry(
        id: id,
        date: DateTime.utc(2026, 10, 1),
        type: EntryType.expense,
        amount: 100,
        account: cash,
        category: starterFood,
        parts: parts,
      );
      ledger.categoryCommands.addCategory(
        Category('早餐', 'food', 1, id: 'under', parent: starterFood),
      );
      ledger.entryCommands.addAll([
        buy('whole'),
        buy('parts', parts: const [(starterFood, 60), ('交通', 40)]),
        buy('gone'),
        Entry(
          id: 'pay',
          date: DateTime.utc(2026, 10, 1),
          type: EntryType.transfer,
          amount: 1000,
          account: bank,
          to: cash,
          category: transferCategory,
          fee: 20,
          feeAs: starterFood,
        ),
      ]);
      ledger.entryCommands.removeAll(['gone']);
      ledger.budgetCommands.setBudget(starterFood, 5000);
      ledger.recurringCommands.saveRecurring(
        Recurring(
          id: 'r',
          name: '便當',
          amount: 90,
          day: 1,
          account: cash,
          category: starterFood,
        ),
      );
      await ledger.settled;
      expect(ledger.problem.value, isNull);
      kept = store!.row('category', food.id)!.body;
      store!.write(
        (w) => w.put(
          'category',
          food.id,
          jsonEncode({...row('category', food.id), '_v': 99}),
        ),
      );
      ledger = await load();
      expect(source.quarantined.single.key, 'category/${food.id}');
      return ledger;
    }

    /// The book once this version reads 飲食日常 again.
    Future<Ledger> readAgain() {
      store!.write((w) => w.put('category', food.id, kept));
      return load();
    }

    void expectAllUnder(Ledger ledger, String name) {
      expect(ledger.entries.byId('whole')!.category, name);
      expect(ledger.entries.byId('parts')!.parts, [(name, 60), ('交通', 40)]);
      expect(ledger.entries.byId('pay')!.feeAs, name);
      expect(ledger.trash.all.single.entry.category, name);
      expect(ledger.budgets.forCategory(name).limit, 6000);
      expect(ledger.recurring.byId('r')!.category, name);
      expect(ledger.category('早餐').parent, name);
    }

    test('what is written keeps naming it by its id, and is under it again '
        'once it can be read', () async {
      var ledger = await setAside();
      for (final id in ['whole', 'parts', 'pay']) {
        ledger.entryCommands.replace(
          ledger.entries.byId(id)!.withLabels(merchant: '小七'),
        );
      }
      ledger.budgetCommands.setBudget(food.id, 6000);
      ledger.recurringCommands.saveRecurring(
        ledger.recurring.byId('r')!.copyWith(amount: 95),
      );
      ledger.categoryCommands.updateCategory(
        '早餐',
        ledger.category('早餐').copyWith(place: 2),
      );
      await ledger.settled;
      expect(ledger.problem.value, isNull);
      expect(row('entry', 'whole')['categoryId'], food.id);
      expect(row('entry', 'whole').containsKey('category'), isFalse);
      ledger = await readAgain();
      expectAllUnder(ledger, starterFood);
      // Linked by the id, a new name reaches them.
      ledger.categoryCommands.updateCategory(
        starterFood,
        ledger.category(starterFood).copyWith(name: '吃飯'),
      );
      await ledger.settled;
      expectAllUnder(await load(), '吃飯');
    });

    test('what an earlier version wrote then, its id in place of its name, '
        'is under it again too', () async {
      await setAside();
      Map<String, Object?> byName(Map<String, Object?> json, String key) =>
          {...json, key: food.id}..remove('${key}Id');
      store!.write((w) {
        void put(String shelf, String id, Map<String, Object?> json) =>
            w.put(shelf, id, jsonEncode(json));
        put('entry', 'whole', byName(row('entry', 'whole'), 'category'));
        put('entry', 'parts', {
          ...byName(row('entry', 'parts'), 'category'),
          'parts': [
            {'name': food.id, 'amount': 60},
            (row('entry', 'parts')['parts']! as List)[1],
          ],
        });
        put('entry', 'pay', byName(row('entry', 'pay'), 'feeAs'));
        final trash = row('trash', 'gone');
        put('trash', 'gone', {
          ...trash,
          'entry': byName(trash['entry']! as Map<String, Object?>, 'category'),
        });
        put('budget', food.id, {
          ...byName(row('budget', food.id), 'category'),
          'limit': 6000,
        });
        put('recurring', 'r', byName(row('recurring', 'r'), 'category'));
        put('category', 'under', byName(row('category', 'under'), 'parent'));
      });
      expectAllUnder(await readAgain(), starterFood);
    });
  });

  test('a category made later takes over what named it by name', () async {
    var ledger = await load();
    final cash = ledger.accounts.all.first.id;
    // Named before any category had the name: kept by the name.
    ledger.entryCommands.add(
      Entry(
        id: 'e1',
        date: DateTime.utc(2026, 10, 2),
        type: EntryType.expense,
        amount: 30,
        account: cash,
        category: '飲食日常',
        parts: const [('寵物', 10), ('飲食日常', 20)],
      ),
    );
    ledger.entryCommands.add(
      Entry(
        id: 'pay',
        date: DateTime.utc(2026, 10, 2),
        type: EntryType.transfer,
        amount: 1000,
        account: ledger.accounts.all.last.id,
        to: cash,
        category: transferCategory,
        fee: 20,
        feeAs: '寵物',
      ),
    );
    ledger.budgetCommands.setBudget('寵物', 900);
    await ledger.settled;
    expect(row('budget', '寵物')['category'], '寵物');
    expect(row('entry', 'e1')['parts'], [
      {'name': '寵物', 'amount': 10},
      {'categoryId': ledger.category('飲食日常').id, 'amount': 20},
    ]);

    ledger.categoryCommands.addCategory(Category('寵物', 'pet', 0xFF123456));
    await ledger.settled;
    final pet = ledger.category('寵物').id;
    expect(store!.row('budget', '寵物'), isNull);
    expect(row('budget', pet)['categoryId'], pet);
    expect((row('entry', 'e1')['parts']! as List).first, {
      'categoryId': pet,
      'amount': 10,
    });

    ledger.categoryCommands.updateCategory(
      '寵物',
      ledger.category('寵物').copyWith(name: '毛孩'),
    );
    await ledger.settled;
    expect(ledger.problem.value, isNull);
    ledger = await load();
    expect(ledger.budgets.all.map((b) => (b.category, b.limit)), [('毛孩', 900)]);
    expect(ledger.entries.byId('e1')!.parts.first, ('毛孩', 10));
    expect(ledger.entries.byId('pay')!.feeAs, '毛孩');
  });

  group('the starting records', () {
    test('are given to a new book only, not again once removed', () async {
      final ledger = await load();
      expect(ledger.accounts.all, hasLength(2));
      expect(store!.meta(EncryptedDatabase.bookVersionKey), bookVersion);
      store!.write((w) {
        for (final a in ledger.accounts.all) {
          w.drop('account', a.id);
        }
      });
      final again = await load();
      expect(again.accounts.all, isEmpty);
      expect(store!.rows(shelf: 'account'), isEmpty);
    });

    test('are not given to a book an earlier version kept', () async {
      // As 0.22.0 kept a book whose person removed every account: no
      // version noted, categories but no accounts.
      final s = open();
      s.write((w) {
        w.put(
          'category',
          'c1',
          jsonEncode({'id': 'c1', 'name': '飲食', 'icon': 'food', 'color': 1}),
        );
      });
      final revision = s.revision;
      final ledger = await load();
      expect(ledger.accounts.all, isEmpty);
      expect(ledger.categories.all.map((c) => c.name), ['飲食']);
      expect(store!.meta(EncryptedDatabase.bookVersionKey), bookVersion);
      // Opening wrote no change of the book.
      expect(store!.revision, revision);
    });
  });

  group('a row no app would write still lets the book open', () {
    // The least such rows, each beside a sound entry: a _v
    // that is no version, a sale of fewer than no shares, what
    // restore's shape rules refuse.
    final rows = <String, String>{
      'vInf':
          '{"_v":1e999,"id":"vInf","date":"2026-09-04",'
          '"type":"expense","amount":5,"account":"a1"}',
      'vMinusInf': '{"_v":-1e999,"id":"vMinusInf"}',
      'vHuge': '{"_v":1.0e400,"id":"vHuge"}',
      'vFraction': jsonEncode({...entry('vFraction'), '_v': 2.9}),
      'vMinus': jsonEncode({...entry('vMinus'), '_v': -5}),
      'sellMinus': jsonEncode({
        ...entry('sellMinus'),
        'type': 'sell',
        'holding': '2330',
        'shares': -5,
      }),
      'sharesMax': jsonEncode({
        ...entry('sharesMax'),
        'type': 'buy',
        'holding': '2330',
        'shares': 9223372036854775807,
      }),
      'amountMax': jsonEncode(entry('amountMax', amount: 9223372036854775807)),
      'instalments': jsonEncode({
        ...entry('instalments'),
        'installments': 99999999999,
      }),
      'nowhere': jsonEncode({...entry('nowhere'), 'type': 'transfer'}),
    };

    for (final (how, pad) in [
      ('on the screen\'s isolate', 0),
      ('on a worker, past 2,000 rows', 2001),
    ]) {
      test(how, () async {
        await load();
        store!.write((w) {
          w.put('entry', 'ok', jsonEncode(entry('ok')));
          rows.forEach((id, body) => w.put('entry', id, body));
          for (var i = 0; i < pad; i++) {
            w.put('entry', 'pad$i', jsonEncode(entry('pad$i')));
          }
        });
        source = SqlLedgerDataSource(
          open(),
          clock: FixedClock(UtcInstant(now)),
        );
        final ledger = await source.load();
        expect(ledger.entries.all, hasLength(1 + pad));
        expect(ledger.entries.all.map((e) => e.id), contains('ok'));
        expect(
          {for (final q in source.quarantined) q.key},
          {for (final id in rows.keys) 'entry/$id'},
        );
        expect(source.quarantined.map((q) => q.reason).toSet(), {
          QuarantineReason.invalid,
        });
        // Each is still kept exactly as it was.
        for (final MapEntry(key: id, value: body) in rows.entries) {
          expect(store!.row('entry', id)!.body, body);
        }
      });
    }

    test('restoring a backup refuses the same rows', () {
      for (final MapEntry(key: id, value: body) in rows.entries) {
        expect(
          () => SqlLedgerDataSource.check('entry', id, body),
          throwsA(isA<FormatException>()),
          reason: id,
        );
      }
      SqlLedgerDataSource.check('entry', 'ok', jsonEncode(entry('ok')));
    });
  });

  test('notes of deletions are let go once the trash would be: by its '
      'count of time, never the phone\'s clock', () async {
    await load();
    final count = store!.meta('trashClock')!;
    const day = Duration.millisecondsPerDay;
    // The clock a year on means nothing to them.
    final at = DateTime.utc(2027, 10, 4).millisecondsSinceEpoch;
    store!.write((w) {
      w.put(
        'gone',
        'entry/old',
        jsonEncode({'at': at, 'clock': count, 'counted': 0}),
      );
      w.put(
        'gone',
        'entry/new',
        jsonEncode({'at': 0, 'clock': count, 'counted': 20 * day}),
      );
      // Of no count (a version before the count wrote it): stamped with
      // the count as the book opens, kept 30 days from then.
      w.put('gone', 'entry/before', jsonEncode({'at': at}));
      w.put('gone', 'entry/odd', 'not a note');
    });
    final revision = store!.revision;
    now = now.add(const Duration(days: 29));
    await load();
    expect(store!.rows(shelf: 'gone'), hasLength(4));
    now = now.add(const Duration(days: 6));
    await load();
    expect(store!.rows(shelf: 'gone').map((r) => r.id), [
      'entry/new',
      'entry/before',
      'entry/odd',
    ]);
    // Letting the notes go is not a change of the book.
    expect(store!.revision, revision);
  });
}
