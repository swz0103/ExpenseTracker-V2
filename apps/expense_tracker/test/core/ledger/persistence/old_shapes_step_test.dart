import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/diagnostics/error_steps.dart';
import 'package:expense_tracker/src/core/ledger/journal/old_shapes.dart';
import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/book_settings_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/book_migrations.dart';
import 'package:expense_tracker/src/core/ledger/persistence/old_shapes_step.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/platform/book_damage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

import '../../../scenarios/ledger/journal/awkward_book.dart' show keptFile;
import '../journal/posted_book.dart';

/// Book step 9 (D153): a book of version 8 holding the old shapes of
/// JRN-01, 02, 05 and 09 has those it can put right put right once, at
/// the rates of their own day, with what was done kept; those with no
/// rate of their day, and every other shape, are left as they were.
void main() {
  late Directory directory;
  final key = StorageKey.random();
  EncryptedDatabase? store;
  final clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 4, 4)));

  setUp(() => directory = Directory.systemTemp.createTempSync('jrn-step-'));
  tearDown(() {
    store?.close();
    store = null;
    directory.deleteSync(recursive: true);
  });

  EncryptedDatabase open() {
    store?.close();
    return store = EncryptedDatabase.open(
      File('${directory.path}/book.db'),
      key,
    );
  }

  Future<Ledger> load() => SqlLedgerDataSource(open(), clock: clock).load();

  /// A book of version 8 with one record of each shape the step puts
  /// right, one with no rate of its day, and USD's board of Sep 13 only.
  void writeBook() {
    final s = open();
    String row(Map<String, Object?> json) => jsonEncode({...json, '_v': 2});
    s.write((w) {
      for (final a in [
        {'id': 'bank', 'name': '銀行', 'kind': 'bank', 'opening': 500000},
        {
          'id': 'usd',
          'name': '美元',
          'kind': 'bank',
          'opening': 100000,
          'currency': 'USD',
        },
      ]) {
        w.put('account', a['id']! as String, row(a));
      }
      w.put(
        'category',
        'c-food',
        row({'id': 'c-food', 'name': '飲食', 'icon': 'food', 'color': 1}),
      );
      for (final e in [
        // JRN-01: US$100 of spending on a day with a board.
        {
          'id': 'bare',
          'date': '2026-09-13',
          'type': 'expense',
          'amount': 10000,
          'account': 'usd',
          'categoryId': 'c-food',
        },
        // JRN-01 on a day with no board: left for the person.
        {
          'id': 'bare-later',
          'date': '2026-09-14',
          'type': 'expense',
          'amount': 5000,
          'account': 'usd',
          'categoryId': 'c-food',
        },
        // JRN-02: NT$32,000 into the US$ account, nothing said arrived.
        {
          'id': 'across',
          'date': '2026-09-13',
          'type': 'transfer',
          'amount': 32000,
          'account': 'bank',
          'to': 'usd',
        },
        // JRN-05: US$10 out with a fee of US$5.
        {
          'id': 'fee',
          'date': '2026-09-13',
          'type': 'transfer',
          'amount': 1000,
          'account': 'usd',
          'to': 'bank',
          'fee': 500,
          'received': 320,
        },
        // JRN-09: spending on an account the book does not keep.
        {
          'id': 'gone',
          'date': '2026-09-20',
          'type': 'expense',
          'amount': 250,
          'account': 'closed',
          'categoryId': 'c-food',
        },
      ]) {
        w.put('entry', e['id']! as String, row(e));
      }
      w.put(
        'market',
        'day:2026-09-13',
        jsonEncode({
          'rates': {'USD': 32.0},
          'sell': {'USD': 32.5},
        }),
      );
      w.setMeta(EncryptedDatabase.bookVersionKey, 8);
    });
  }

  test('JRN-01, 02, 05 and 09 are put right at their own day\'s rate, '
      'once, and kept to show', () async {
    writeBook();
    final ledger = await load();
    Entry of(String id) => ledger.entries.byId(id)!;
    final market = ledger.marketData;
    final day = DateTime.utc(2026, 9, 13);

    // JRN-01: US$100 at 32 is NT$3,200, as 記一筆 works it out.
    expect(of('bare').home, 3200);
    expect(of('bare').home, market.toHomeOn(10000, 'USD', day));
    // No board of Sep 14: left as it was, for the person.
    expect(of('bare-later').home, isNull);
    // JRN-02: what NT$32,000 buys at the selling rate.
    expect(of('across').received, market.convertOn(32000, 'TWD', 'USD', day));
    expect(of('across').received, isNotNull);
    // JRN-05: the transfer keeps no fee; the US$5 is spending of its own,
    // NT$160, under the fee's category.
    expect(of('fee').fee, 0);
    final fee = of('fee-fee');
    expect(
      (fee.type, fee.amount, fee.account, fee.home, fee.category),
      (EntryType.expense, 500, 'usd', 160, feeCategory),
    );
    // JRN-09: on the archived 找不到的帳戶, an empty NT$ bank account
    // outside net worth (R112-1).
    expect(of('gone').account, missingAccountId);
    final missing = ledger.account(missingAccountId);
    expect(
      (
        missing.name,
        missing.archived,
        missing.currency,
        missing.opening,
        missing.inNetWorth,
      ),
      ('找不到的帳戶', true, 'TWD', 0, false),
    );

    expect(
      ledger.settings.autoFixes,
      unorderedEquals([
        AutoFix(
          entry: 'bare',
          kind: AutoFixKind.home,
          on: DateTime.utc(2026, 10, 4),
        ),
        AutoFix(
          entry: 'across',
          kind: AutoFixKind.received,
          on: DateTime.utc(2026, 10, 4),
        ),
        AutoFix(
          entry: 'fee',
          kind: AutoFixKind.fee,
          on: DateTime.utc(2026, 10, 4),
          made: 'fee-fee',
        ),
        AutoFix(
          entry: 'gone',
          kind: AutoFixKind.moved,
          on: DateTime.utc(2026, 10, 4),
          from: 'closed',
        ),
      ]),
    );
    // Every figure of the app is the journal's; only the one left keeps
    // an old shape.
    final parity = await parityOf(ledger);
    expect(parity, isA<InParity>());
    expect(parity.shapes, {OldShape.foreignWithoutHome: 1});
    expect(ledger.recordsNeedingReview().map((r) => r.record), ['bare-later']);

    // Opened again: nothing is done twice.
    final before = store!.row(settingShelf, autoFixSettingId)!.body;
    final again = await load();
    expect(again.entries.all.length, ledger.entries.all.length);
    expect(store!.row(settingShelf, autoFixSettingId)!.body, before);
  });

  test('a book with nothing to put right keeps no row of fixes', () async {
    final s = open();
    s.write((w) {
      w.put(
        'account',
        'bank',
        jsonEncode({
          'id': 'bank',
          'name': '銀行',
          'kind': 'bank',
          'opening': 0,
          '_v': 2,
        }),
      );
      w.setMeta(EncryptedDatabase.bookVersionKey, 8);
    });
    final ledger = await load();
    expect(ledger.settings.autoFixes, isEmpty);
    expect(store!.row(settingShelf, autoFixSettingId), isNull);
  });

  test('the fixes kept read back as written; one unreadable is left out', () {
    final fixes = [
      AutoFix(entry: 'a', kind: AutoFixKind.home, on: DateTime.utc(2026, 1, 2)),
      AutoFix(
        entry: 'b',
        kind: AutoFixKind.fee,
        on: DateTime.utc(2026, 1, 2),
        made: 'b-fee',
      ),
      AutoFix(
        entry: 'c',
        kind: AutoFixKind.moved,
        on: DateTime.utc(2026, 1, 2),
        from: 'closed',
      ),
    ];
    expect(autoFixesKept(autoFixesBody(fixes)), fixes);
    expect(autoFixesKept(null), isEmpty);
    expect(autoFixesKept('not json'), isEmpty);
    expect(
      autoFixesKept(
        jsonEncode({
          'fixes': [
            {'entry': 'a', 'kind': 'nothing', 'on': '2026-01-02'},
            {'entry': 'b', 'kind': 'home', 'on': 'later'},
            {'entry': 'c', 'kind': 'moved', 'on': '2026-01-02'},
          ],
        }),
      ),
      [
        AutoFix(
          entry: 'c',
          kind: AutoFixKind.moved,
          on: DateTime.utc(2026, 1, 2),
        ),
      ],
    );
  });

  group('reviews 112 and 114', () {
    final today = DateTime.utc(2026, 10, 4);
    String row(Map<String, Object?> json, {int v = 2}) =>
        jsonEncode({...json, '_v': v});

    /// A book written by [write], at [version], opened as the app opens
    /// it, in a directory of its own.
    Future<(Ledger, EncryptedDatabase)> openBook(
      void Function(RowWriter w) write,
      int version,
    ) async {
      final dir = Directory.systemTemp.createTempSync('jrn-r112-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final s = EncryptedDatabase.open(File('${dir.path}/book.db'), key);
      addTearDown(s.close);
      s.write((w) {
        write(w);
        w.setMeta(EncryptedDatabase.bookVersionKey, version);
      });
      final ledger = await SqlLedgerDataSource(s, clock: clock).load();
      return (ledger, s);
    }

    void rates(RowWriter w) {
      for (final (day, usd, jpy) in [
        ('2026-09-13', 32.0, 0.22),
        ('2026-09-14', 32.1, 0.22),
        ('2026-09-18', 32.2, 0.21),
        ('2026-10-04', 32.5, 0.21),
      ]) {
        w.put(
          'market',
          'day:$day',
          jsonEncode({
            'rates': {'USD': usd, 'JPY': jpy},
          }),
        );
      }
    }

    void bank(RowWriter w) => w.put(
      'account',
      'bank',
      row({'id': 'bank', 'name': '銀行', 'kind': 'bank', 'opening': 500000}),
    );

    void entry(RowWriter w, Map<String, Object?> e) =>
        w.put('entry', e['id']! as String, row(e));

    /// The kept book of every old shape (awkward_book.dart), the boards
    /// of their days, and the records of JRN-09 of every kind: income,
    /// a transfer out of and into an account not kept, one between two
    /// such accounts, and records naming an account set aside.
    void everyShape(RowWriter w) {
      final kept =
          jsonDecode(File(keptFile).readAsStringSync()) as Map<String, Object?>;
      for (final MapEntry(key: shelf, value: bodies) in kept.entries) {
        for (final body in bodies! as List) {
          final id = (jsonDecode(body as String) as Map)['id']! as String;
          w.put(shelf, id, body);
        }
      }
      rates(w);
      for (final e in [
        {
          'id': 'gone-pay',
          'date': '2026-09-25',
          'type': 'income',
          'amount': 50000,
          'account': 'payroll',
          'categoryId': 'c-pay',
        },
        {
          'id': 'gone-out',
          'date': '2026-09-26',
          'type': 'transfer',
          'amount': 7000,
          'account': 'closed2',
          'to': 'bank',
        },
        {
          'id': 'gone-in',
          'date': '2026-09-27',
          'type': 'transfer',
          'amount': 3000,
          'account': 'bank',
          'to': 'closed2',
        },
        // R114-1: across currencies, into and out of a foreign account,
        // on a day with a board; one with a foreign fee.
        {
          'id': 'gone-usd-in',
          'date': '2026-09-13',
          'type': 'transfer',
          'amount': 700000,
          'account': 'closed-usd',
          'to': 'usd',
        },
        {
          'id': 'gone-usd-out',
          'date': '2026-09-14',
          'type': 'transfer',
          'amount': 5000,
          'account': 'usd',
          'to': 'closed-usd',
          'fee': 100,
        },
        {
          'id': 'gone-both',
          'date': '2026-09-28',
          'type': 'transfer',
          'amount': 1000,
          'account': 'gone-a',
          'to': 'gone-b',
        },
        {
          'id': 'on-later',
          'date': '2026-09-29',
          'type': 'expense',
          'amount': 400,
          'account': 'later',
          'categoryId': 'c-food',
        },
      ]) {
        entry(w, e);
      }
      w.put(
        'account',
        'later',
        row({
          'id': 'later',
          'name': '新版帳戶',
          'kind': 'bank',
          'opening': 0,
        }, v: 99),
      );
    }

    test('R112-1, R114-1: net worth is what it was before the steps, on a '
        'book of every old shape; only what JRN-02 now says arrived between '
        'two accounts the book keeps changes it, as put right', () async {
      final (before, written) = await openBook(everyShape, bookVersion);
      final (after, _) = await openBook(everyShape, 8);
      // Every old shape is there, and each fix the step makes was made.
      expect({
        for (final r in before.recordsNeedingReview()) r.shape,
      }, OldShape.values.toSet());
      expect({
        for (final f in after.settings.autoFixes) f.kind,
      }, AutoFixKind.values.toSet());
      // A record moved is moved and nothing more (R114-1); every other
      // fix is of a record naming only accounts the book keeps.
      final moved = {
        for (final f in after.settings.autoFixes)
          if (f.kind == AutoFixKind.moved) f.entry,
      };
      expect(moved, containsAll(['gone-usd-in', 'gone-usd-out']));
      for (final f in after.settings.autoFixes) {
        if (f.kind == AutoFixKind.moved) continue;
        expect(moved, isNot(contains(f.entry)), reason: '$f');
        final e = after.entries.byId(f.entry)!;
        expect([e.account, e.to], isNot(contains(missingAccountId)));
      }
      expect(after.entries.byId('gone-usd-in')!.received, isNull);
      expect(after.entries.byId('gone-usd-out')!.fee, 100);
      expect(after.entries.byId('gone-usd-out-fee'), isNull);
      final received = {
        for (final f in after.settings.autoFixes)
          if (f.kind == AutoFixKind.received)
            f.entry: after.entries.byId(f.entry)!.received!,
      };
      expect(
        {for (final id in received.keys) after.entries.byId(id)!.to},
        {'jpy'},
      );
      // The book as it was, with only what JRN-02 put right said by hand.
      final (said, _) = await openBook((w) {
        everyShape(w);
        for (final MapEntry(key: id, value: got) in received.entries) {
          final json = jsonDecode(
            written.row('entry', id)!.body,
          ) as Map<String, Object?>;
          w.put('entry', id, jsonEncode({...json, 'received': got}));
        }
      }, bookVersion);
      final was = said.balanceService.netWorth(today);
      final now = after.balanceService.netWorth(today);
      expect(was.net, isNot(before.balanceService.netWorth(today).net));
      expect(now.net, was.net);
      expect(now.saved, was.saved);
      expect(now.invested, was.invested);
      expect(now.lent, was.lent);
      expect(now.owed, was.owed);
      expect(now.owedBy, was.owedBy);
      expect(now.heldBy, was.heldBy);
      expect(now.heldBy.keys, isNot(contains(missingAccountId)));
      expect(after.account(missingAccountId).inNetWorth, isFalse);
    });

    test(
      'R112-1: with nothing JRN-02 to put right, net worth is exactly '
      'what it was (the probe: NT\$7,000 out of an account not kept)',
      () async {
        void book(RowWriter w) {
          bank(w);
          entry(w, {
            'id': 'gone-out',
            'date': '2026-09-26',
            'type': 'transfer',
            'amount': 7000,
            'account': 'closed',
            'to': 'bank',
          });
          entry(w, {
            'id': 'gone-pay',
            'date': '2026-09-25',
            'type': 'income',
            'amount': 50000,
            'account': 'payroll',
          });
        }

        final (before, _) = await openBook(book, bookVersion);
        final (after, _) = await openBook(book, 8);
        expect(after.entries.byId('gone-out')!.account, missingAccountId);
        expect(
          after.balanceService.netWorth(today).net,
          before.balanceService.netWorth(today).net,
        );
        expect(after.balanceService.netWorth(today).net, 507000);
      },
    );

    test(
      'R112-3: an account set aside is not missing, its records left '
      'as they were; one not kept is moved, the account it named kept',
      () async {
        void book(RowWriter w) {
          bank(w);
          w.put(
            'account',
            'later',
            row({
              'id': 'later',
              'name': '新版帳戶',
              'kind': 'bank',
              'opening': 0,
            }, v: 99),
          );
          w.put('account', 'broken', 'not json');
          entry(w, {
            'id': 'on-later',
            'date': '2026-09-20',
            'type': 'expense',
            'amount': 400,
            'account': 'later',
          });
          entry(w, {
            'id': 'into-broken',
            'date': '2026-09-21',
            'type': 'transfer',
            'amount': 900,
            'account': 'bank',
            'to': 'broken',
          });
          entry(w, {
            'id': 'gone',
            'date': '2026-09-22',
            'type': 'expense',
            'amount': 250,
            'account': 'closed',
          });
        }

        final (_, written) = await openBook(book, bookVersion);
        final (ledger, s) = await openBook(book, 8);
        for (final id in ['on-later', 'into-broken']) {
          expect(s.row('entry', id)!.body, written.row('entry', id)!.body);
        }
        expect(s.row('account', 'later')!.body, contains('"_v":99'));
        expect(ledger.entries.byId('gone')!.account, missingAccountId);
        expect(ledger.settings.autoFixes, [
          AutoFix(
            entry: 'gone',
            kind: AutoFixKind.moved,
            on: today,
            from: 'closed',
          ),
        ]);
      },
    );

    test('R112-7: a transfer between two accounts not kept is left as it '
        'was, listed; never a transfer to itself', () async {
      void book(RowWriter w) {
        bank(w);
        entry(w, {
          'id': 'a-to-b',
          'date': '2026-09-22',
          'type': 'transfer',
          'amount': 1000,
          'account': 'gone-a',
          'to': 'gone-b',
        });
        entry(w, {
          'id': 'a-to-a',
          'date': '2026-09-23',
          'type': 'transfer',
          'amount': 500,
          'account': 'gone-a',
          'to': 'gone-a',
        });
      }

      final (_, written) = await openBook(book, bookVersion);
      final (ledger, s) = await openBook(book, 8);
      for (final id in ['a-to-b', 'a-to-a']) {
        expect(s.row('entry', id)!.body, written.row('entry', id)!.body);
      }
      expect(s.row('account', missingAccountId), isNull);
      expect(ledger.settings.autoFixes, isEmpty);
      expect(
        {for (final r in ledger.recordsNeedingReview()) (r.record, r.shape)},
        {
          ('a-to-b', OldShape.missingAccount),
          ('a-to-a', OldShape.missingAccount),
        },
      );
    });

    test(
      'R112-6: the fee taken out of a transfer takes its category with '
      'it, kept by id or by name alike; a loan\'s repayment keeps it',
      () async {
        void book(RowWriter w) {
          bank(w);
          rates(w);
          for (final a in [
            {
              'id': 'usd',
              'name': '美元',
              'kind': 'bank',
              'opening': 100000,
              'currency': 'USD',
            },
            {'id': 'loan', 'name': '房貸', 'kind': 'loan', 'opening': -1000000},
          ]) {
            w.put('account', a['id']! as String, row(a));
          }
          w.put(
            'category',
            'c-int',
            row({'id': 'c-int', 'name': '利息', 'icon': 'other', 'color': 1}),
          );
          Map<String, Object?> pay(
            String id,
            String to,
            String key,
            String c,
          ) => {
            'id': id,
            'date': '2026-09-13',
            'type': 'transfer',
            'amount': 1000,
            'account': 'usd',
            'to': to,
            'fee': 200,
            'received': 32000,
            key: c,
          };
          for (final e in [
            pay('by-id', 'bank', 'feeAsId', 'c-int'),
            pay('by-name', 'bank', 'feeAs', '舊利息'),
            pay('loan-id', 'loan', 'feeAsId', 'c-int'),
            pay('loan-name', 'loan', 'feeAs', '舊利息'),
          ]) {
            entry(w, e);
          }
        }

        final (before, _) = await openBook(book, bookVersion);
        final (after, s) = await openBook(book, 8);
        Map<String, Object?> kept(String id) =>
            jsonDecode(s.row('entry', id)!.body) as Map<String, Object?>;
        for (final id in ['by-id', 'by-name']) {
          expect(
            kept(id).keys,
            isNot(anyOf(contains('fee'), contains('feeAs'))),
          );
          expect(kept(id).keys, isNot(contains('feeAsId')));
          expect(after.entries.byId(id)!.feeAs, isNull);
        }
        expect(kept('loan-id')['feeAsId'], 'c-int');
        expect(kept('loan-name')['feeAs'], '舊利息');
        expect(after.entries.byId('loan-id')!.feeAs, '利息');
        expect(after.entries.byId('loan-name')!.feeAs, '舊利息');
        for (final (id, category) in [
          ('by-id', '利息'),
          ('by-name', '舊利息'),
          ('loan-id', '利息'),
          ('loan-name', '舊利息'),
        ]) {
          expect(kept(id).keys, isNot(contains('fee')));
          expect(after.entries.byId('$id-fee')!.category, category);
        }
        // The loan counts what was paid back as before.
        expect(
          after.balanceService.loanUnmarked('loan'),
          before.balanceService.loanUnmarked('loan'),
        );
      },
    );

    test('step 10: 找不到的帳戶 as the first step 9 made it is put outside '
        'net worth, once; one the person made their own is left', () async {
      Map<String, Object?> made({String name = '找不到的帳戶'}) => {
        'id': missingAccountId,
        'name': name,
        'kind': 'bank',
        'opening': 0,
        'archived': true,
      };
      void at9(RowWriter w, Map<String, Object?> account) {
        bank(w);
        w.put('account', missingAccountId, row(account));
        entry(w, {
          'id': 'gone-out',
          'date': '2026-09-26',
          'type': 'transfer',
          'amount': 7000,
          'account': missingAccountId,
          'to': 'bank',
        });
        w.put(
          settingShelf,
          autoFixSettingId,
          autoFixesBody([
            AutoFix(
              entry: 'gone-out',
              kind: AutoFixKind.moved,
              on: DateTime.utc(2026, 10, 1),
            ),
          ]),
        );
      }

      // Before the first step 9: the record named an account not kept.
      final (never, _) = await openBook((w) {
        bank(w);
        entry(w, {
          'id': 'gone-out',
          'date': '2026-09-26',
          'type': 'transfer',
          'amount': 7000,
          'account': 'closed',
          'to': 'bank',
        });
      }, bookVersion);
      final (ledger, s) = await openBook((w) => at9(w, made()), 9);
      expect(ledger.account(missingAccountId).inNetWorth, isFalse);
      expect(
        ledger.balanceService.netWorth(today).net,
        never.balanceService.netWorth(today).net,
      );
      expect(s.meta(EncryptedDatabase.bookVersionKey), bookVersion);
      // The account it named was kept nowhere: none is said.
      expect(ledger.settings.autoFixes.single.from, isNull);
      // Nothing done twice.
      final body = s.row('account', missingAccountId)!.body;
      bringUpBook(s, today: today);
      final again = await SqlLedgerDataSource(s, clock: clock).load();
      expect(s.row('account', missingAccountId)!.body, body);
      expect(again.account(missingAccountId).inNetWorth, isFalse);

      // Renamed by the person: theirs, left counted.
      final (own, _) = await openBook((w) => at9(w, made(name: '舊薪資帳戶')), 9);
      expect(own.account(missingAccountId).inNetWorth, isTrue);
    });

    // Review 114: a record step 9 moves is moved and nothing more, and
    // step 11 takes off what the releases before said arrived on one.
    void usdBook(RowWriter w) {
      bank(w);
      w.put(
        'account',
        'usd',
        row({
          'id': 'usd',
          'name': '美元',
          'kind': 'bank',
          'opening': 0,
          'currency': 'USD',
        }),
      );
      w.put(
        'market',
        'day:2026-09-13',
        jsonEncode({
          'rates': {'USD': 32.0},
          'sell': {'USD': 32.5},
        }),
      );
    }

    Map<String, Object?> transfer(
      String id,
      String from,
      String to,
      int amount, {
      int? received,
      int? fee,
    }) => {
      'id': id,
      'date': '2026-09-13',
      'type': 'transfer',
      'amount': amount,
      'account': from,
      'to': to,
      'received': ?received,
      'fee': ?fee,
    };

    Map<String, Object?> keptJson(EncryptedDatabase s, String id) =>
        jsonDecode(s.row('entry', id)!.body) as Map<String, Object?>;

    /// The book [write] writes at version 8, through step 9 alone: what
    /// it did, before step 11 could take anything off.
    EncryptedDatabase stepNineAlone(void Function(RowWriter w) write) {
      final dir = Directory.systemTemp.createTempSync('jrn-r114-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final s = EncryptedDatabase.open(File('${dir.path}/book.db'), key);
      addTearDown(s.close);
      s.write((w) {
        write(w);
        w.setMeta(EncryptedDatabase.bookVersionKey, 8);
      });
      bringUpBook(s, today: today, steps: bookSteps.take(9).toList());
      expect(s.meta(EncryptedDatabase.bookVersionKey), 9);
      return s;
    }

    List<AutoFix> fixesOf(EncryptedDatabase s) =>
        autoFixesKept(s.row(settingShelf, autoFixSettingId)?.body);

    for (final (way, from, to, worth) in [
      ('into a kept US\$ account', 'old-usd', 'usd', 724000),
      ('out of a kept US\$ account', 'usd', 'old-usd', 272500),
    ]) {
      test('R114-1: a transfer $way from or to an account not kept is moved '
          'and nothing more: what arrived is not worked out, net worth as '
          'it was (the probe)', () async {
        void book(RowWriter w) {
          usdBook(w);
          entry(w, transfer('closing', from, to, 700000));
        }

        final (before, _) = await openBook(book, bookVersion);
        final (after, s) = await openBook(book, 8);
        final moved = AutoFix(
          entry: 'closing',
          kind: AutoFixKind.moved,
          on: today,
          from: 'old-usd',
        );
        // Step 9 itself works nothing out, and every step after it.
        for (final kept in [stepNineAlone(book), s]) {
          final json = keptJson(kept, 'closing');
          expect(json.keys, isNot(contains('received')));
          expect(json['amount'], 700000);
          expect(
            [json['account'], json['to']],
            [
              from == 'usd' ? 'usd' : missingAccountId,
              to == 'usd' ? 'usd' : missingAccountId,
            ],
          );
          expect(fixesOf(kept), [moved]);
        }
        expect(after.settings.autoFixes, [moved]);
        expect(
          after.balanceService.worthOf(after.account('usd'), until: today),
          before.balanceService.worthOf(before.account('usd'), until: today),
        );
        expect(after.balanceService.netWorth(today).net, worth);
        expect(before.balanceService.netWorth(today).net, worth);
      });
    }

    test('R114-1: moved records keep their figures, of the same currency '
        'and across, with a foreign fee', () async {
      void book(RowWriter w) {
        usdBook(w);
        for (final e in [
          // NT$ into NT$: the same currency on both sides now.
          transfer('same', 'old-nt', 'bank', 7000),
          // Of a currency not known into US$: across now.
          transfer('across-in', 'old-jpy', 'usd', 300000),
          // US$ out, with a US$ fee, into an account not kept.
          transfer('fee-out', 'usd', 'old-x', 1000, fee: 500),
          // US$ out into an account not kept, nothing said arrived.
          transfer('across-out', 'usd', 'old-y', 2000),
        ]) {
          entry(w, e);
        }
      }

      final (before, written) = await openBook(book, bookVersion);
      final (after, s) = await openBook(book, 8);
      final alone = stepNineAlone(book);
      for (final kept in [alone, s]) {
        for (final id in ['same', 'across-in', 'fee-out', 'across-out']) {
          final was = jsonDecode(written.row('entry', id)!.body) as Map;
          final now = keptJson(kept, id);
          final key = now['account'] == missingAccountId ? 'account' : 'to';
          expect({...now}..remove('_v'), {
            ...({...was}..remove('_v')),
            key: missingAccountId,
          }, reason: id);
        }
        expect(kept.row('entry', 'fee-out-fee'), isNull);
      }
      expect(fixesOf(alone), after.settings.autoFixes);
      expect(
        {for (final f in after.settings.autoFixes) f.kind},
        {AutoFixKind.moved},
      );
      expect(after.settings.autoFixes, hasLength(4));
      final was = before.balanceService.netWorth(today);
      final now = after.balanceService.netWorth(today);
      expect(now.net, was.net);
      expect(now.heldBy, was.heldBy);
      expect(now.owedBy, was.owedBy);
    });

    /// A book as step 9 of [release] (1: no account named kept, 找不到的帳戶
    /// in net worth; 2: as review 112 left it) left it, at the version that
    /// release brought it to: the transfers moved, and what arrived worked
    /// out on [repaired] as if NT\$ had been sent or had arrived.
    void throughStep9(
      RowWriter w,
      int release,
      List<(Map<String, Object?>, String)> repaired,
    ) {
      usdBook(w);
      w.put(
        'account',
        missingAccountId,
        row({
          'id': missingAccountId,
          'name': '找不到的帳戶',
          'kind': 'bank',
          'opening': 0,
          'archived': true,
          if (release == 2) 'inNetWorth': false,
        }),
      );
      final on = DateTime.utc(2026, 10, 1);
      w.put(
        settingShelf,
        autoFixSettingId,
        autoFixesBody([
          for (final (e, named) in repaired) ...[
            AutoFix(
              entry: e['id']! as String,
              kind: AutoFixKind.moved,
              on: on,
              from: release == 2 ? named : null,
            ),
            AutoFix(
              entry: e['id']! as String,
              kind: AutoFixKind.received,
              on: on,
            ),
          ],
        ]),
      );
    }

    for (final release in [1, 2]) {
      test('R114-1 step 11: a book through release $release of step 9 has '
          'what arrived on its moved records taken off, the fix with it; '
          'net worth as before the step; once', () async {
        // What release $release wrote: US$7,000 into `usd` said to have
        // been NT\$7,000 at the 09-13 rate (the probe), and US$500 out of
        // it said to have arrived as NT\$ at its rate.
        final closing = transfer(
          'closing',
          missingAccountId,
          'usd',
          700000,
          received: 2153846,
        );
        final back = transfer(
          'back',
          'usd',
          missingAccountId,
          50000,
          received: 16000,
        );
        void book(RowWriter w) {
          throughStep9(w, release, [(closing, 'old-usd'), (back, 'old-usd')]);
          entry(w, closing);
          entry(w, back);
        }

        // Before step 9: the records named the account not kept.
        final (never, _) = await openBook((w) {
          usdBook(w);
          entry(w, transfer('closing', 'old-usd', 'usd', 700000));
          entry(w, transfer('back', 'usd', 'old-usd', 50000));
        }, bookVersion);
        // As the release left it: net worth multiplied.
        final (wrong, _) = await openBook(book, bookVersion);
        final (after, s) = await openBook(book, release == 1 ? 9 : 10);
        expect(s.meta(EncryptedDatabase.bookVersionKey), bookVersion);
        expect(never.balanceService.netWorth(today).net, 708000);
        expect(
          wrong.balanceService.netWorth(today).net,
          isNot(never.balanceService.netWorth(today).net),
        );
        expect(
          after.balanceService.netWorth(today).net,
          never.balanceService.netWorth(today).net,
        );
        for (final id in ['closing', 'back']) {
          expect(keptJson(s, id).keys, isNot(contains('received')));
          expect(after.entries.byId(id)!.received, isNull);
        }
        expect(
          {for (final f in after.settings.autoFixes) (f.entry, f.kind)},
          {('closing', AutoFixKind.moved), ('back', AutoFixKind.moved)},
        );
        // Listed again as it was before step 9: what arrived is not known.
        expect(
          {
            for (final r in after.recordsNeedingReview())
              if (r.shape == OldShape.crossCurrencyWithoutReceived) r.record,
          },
          {'closing', 'back'},
        );
        // Nothing done twice.
        String rows() => [
          for (final shelf in ['entry', 'account', settingShelf])
            for (final r in s.rows(shelf: shelf)) r.body,
        ].join('\n');
        final once = rows();
        s.write((w) => dropReceivedOnMoved(s, w));
        expect(rows(), once);
      });
    }

    test('R114-1 step 11: a record the person changed since, one moved '
        'back, and what arrived between kept accounts are left; one in the '
        'trash is put right there', () async {
      final edited = transfer(
        'edited',
        missingAccountId,
        'usd',
        700000,
        received: 700000,
      );
      final reNamed = transfer(
        're-named',
        'bank',
        'usd',
        700000,
        received: 2153846,
      );
      final kept = transfer('kept', 'bank', 'usd', 700000, received: 2153846);
      final trashed = transfer(
        'trashed',
        missingAccountId,
        'usd',
        700000,
        received: 2153846,
      );
      void book(RowWriter w) {
        throughStep9(w, 2, [
          (edited, 'old-usd'),
          (reNamed, 'old-usd'),
          (trashed, 'old-usd'),
        ]);
        entry(w, edited);
        entry(w, reNamed);
        entry(w, kept);
        w.put('trash', 'trashed', row({'on': '2026-10-02', 'entry': trashed}));
        // JRN-02 put right between kept accounts: no move beside it.
        final fixes = autoFixesKept(
          jsonEncode({
            'fixes': [
              for (final id in ['edited', 're-named', 'trashed'])
                for (final kind in ['moved', 'received'])
                  {
                    'entry': id,
                    'kind': kind,
                    'on': '2026-10-01',
                    if (kind == 'moved') 'from': 'old-usd',
                  },
              {'entry': 'kept', 'kind': 'received', 'on': '2026-10-01'},
            ],
            '_v': 2,
          }),
        );
        w.put(settingShelf, autoFixSettingId, autoFixesBody(fixes));
      }

      final (_, written) = await openBook(book, bookVersion);
      final (after, s) = await openBook(book, 10);
      for (final id in ['edited', 're-named', 'kept']) {
        expect(s.row('entry', id)!.body, written.row('entry', id)!.body);
      }
      final inTrash =
          jsonDecode(s.row('trash', 'trashed')!.body) as Map<String, Object?>;
      expect((inTrash['entry']! as Map).keys, isNot(contains('received')));
      expect(inTrash['on'], '2026-10-02');
      expect(
        {for (final f in after.settings.autoFixes) (f.entry, f.kind)},
        {
          ('edited', AutoFixKind.moved),
          ('edited', AutoFixKind.received),
          ('re-named', AutoFixKind.moved),
          ('re-named', AutoFixKind.received),
          ('trashed', AutoFixKind.moved),
          ('kept', AutoFixKind.received),
        },
      );
    });

    // Review 115: a month folded between the opening that ran step 9 and
    // the one that runs step 11 keeps no board of the record's day.
    /// The board as an opening leaves it: September's days kept, or folded
    /// into one row of its last figure, and today's board.
    void boards(RowWriter w, {required bool folded}) {
      w.drop('market', 'day:2026-09-13');
      if (folded) {
        w.put(
          'market',
          'day:2026-09-01',
          jsonEncode({
            'rates': {'USD': 31.9},
            'sell': {'USD': 32.4},
            'folded': true,
          }),
        );
      } else {
        w.put(
          'market',
          'day:2026-09-13',
          jsonEncode({
            'rates': {'USD': 32.0},
            'sell': {'USD': 32.5},
          }),
        );
      }
      w.put(
        'market',
        'day:2026-10-04',
        jsonEncode({
          'rates': {'USD': 32.0},
          'sell': {'USD': 32.5},
        }),
      );
    }

    for (final folded in [false, true]) {
      final month = folded ? 'folded since' : 'kept by day';
      test('R115-1 step 11: what arrived on a moved record of a month '
          '$month is taken off, the fix with it; net worth 724,000 (the '
          'probe)', () async {
        final closing = transfer(
          'closing',
          missingAccountId,
          'usd',
          700000,
          received: 2153846,
        );
        void book(RowWriter w) {
          throughStep9(w, 2, [(closing, 'old-usd')]);
          boards(w, folded: folded);
          entry(w, closing);
        }

        final (never, _) = await openBook((w) {
          usdBook(w);
          boards(w, folded: folded);
          entry(w, transfer('closing', 'old-usd', 'usd', 700000));
        }, bookVersion);
        final (wrong, _) = await openBook(book, bookVersion);
        final (after, s) = await openBook(book, 10);
        expect(
          after.marketData.history.foldedMonths,
          folded ? {BusinessDate(2026, 9, 1)} : isEmpty,
        );
        expect(never.balanceService.netWorth(today).net, 724000);
        expect(wrong.balanceService.netWorth(today).net, 1189231);
        expect(after.balanceService.netWorth(today).net, 724000);
        expect(keptJson(s, 'closing').keys, isNot(contains('received')));
        expect(after.entries.byId('closing')!.received, isNull);
        expect(
          {for (final f in after.settings.autoFixes) (f.entry, f.kind)},
          {('closing', AutoFixKind.moved)},
        );
        expect(
          {
            for (final r in after.recordsNeedingReview())
              if (r.shape == OldShape.crossCurrencyWithoutReceived) r.record,
          },
          {'closing'},
        );
      });
    }

    test('R115-1 step 11: a value the person changed is left while the '
        'board of its day is kept; once the month is folded, the fixes '
        'and the account not kept are the mark', () async {
      final edited = transfer(
        'edited',
        missingAccountId,
        'usd',
        700000,
        received: 700000,
      );
      Future<(Ledger, EncryptedDatabase)> opened({required bool folded}) =>
          openBook((w) {
            throughStep9(w, 2, [(edited, 'old-usd')]);
            boards(w, folded: folded);
            entry(w, edited);
          }, 10);

      final (kept, ks) = await opened(folded: false);
      expect(keptJson(ks, 'edited')['received'], 700000);
      expect(kept.entries.byId('edited')!.received, 700000);
      expect(
        {for (final f in kept.settings.autoFixes) (f.entry, f.kind)},
        {('edited', AutoFixKind.moved), ('edited', AutoFixKind.received)},
      );
      final (gone, gs) = await opened(folded: true);
      expect(keptJson(gs, 'edited').keys, isNot(contains('received')));
      expect(
        {for (final f in gone.settings.autoFixes) (f.entry, f.kind)},
        {('edited', AutoFixKind.moved)},
      );
    });

    test('R114-1 step 11: a kept journal is posted afresh from what the '
        'step wrote, in parity', () async {
      final dir = Directory.systemTemp.createTempSync('jrn-r114-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final s = EncryptedDatabase.open(File('${dir.path}/book.db'), key);
      addTearDown(s.close);
      final closing = transfer(
        'closing',
        missingAccountId,
        'usd',
        700000,
        received: 2153846,
      );
      s.write((w) {
        throughStep9(w, 2, [(closing, 'old-usd')]);
        entry(w, closing);
        w.setMeta(EncryptedDatabase.bookVersionKey, bookVersion);
      });
      Future<(Ledger, SqlLedgerDataSource)> open() async {
        final source = SqlLedgerDataSource(s, clock: clock, keepsJournal: true);
        final ledger = await source.load();
        await source.journal.settled;
        return (ledger, source);
      }

      // The journal of the book as release 2 left it, marked.
      await open();
      final marked = s.journal.mark!;
      s.write(
        (w) => w.setMeta(EncryptedDatabase.bookVersionKey, 10),
        counts: false,
      );
      final (ledger, source) = await open();
      expect(ledger.entries.byId('closing')!.received, isNull);
      expect(s.revision, marked.revision);
      expect(source.journal.lastReplay, isNotNull);
      expect(source.journal.lastParity, isA<InParity>());
      expect(ledger.balanceService.netWorth(today).net, 724000);
    });
  });

  group('R112-5: a large book is brought up on a worker', () {
    /// [writeBook]'s book with [plain] more NT\$ entries, so it holds
    /// more rows than a book read here, and one entry whose row reads
    /// but makes no entry (no day): step 9 notes it and leaves it.
    void writeLarge(int plain) {
      writeBook();
      store!.write((w) {
        for (var i = 0; i < plain; i++) {
          w.put(
            'entry',
            'p$i',
            jsonEncode({
              'id': 'p$i',
              'date': '2026-08-01',
              'type': 'expense',
              'amount': 100 + i,
              'account': 'bank',
              'categoryId': 'c-food',
              '_v': 2,
            }),
          );
        }
        w.put(
          'entry',
          'no-day',
          jsonEncode({
            'id': 'no-day',
            'type': 'expense',
            'amount': 1,
            'account': 'usd',
            '_v': 2,
          }),
        );
      });
    }

    List<(String, String, String)> rowsOf(EncryptedDatabase s) => [
      for (final r in s.rows()) (r.shelf, r.id, r.body),
    ];

    test('the same rows as brought up here, in one transaction, and what '
        'it noted kept in the app\'s log', () async {
      writeLarge(2100);
      store!.close();
      store = null;
      final copy = File('${directory.path}/copy.db');
      File('${directory.path}/book.db').copySync(copy.path);
      final here = EncryptedDatabase.open(copy, key);
      addTearDown(here.close);

      final logged = ErrorLog.instance.entries.length;
      final s = open();
      await bringUpBookApart(s, today: DateTime.utc(2026, 10, 4));
      expect(s.meta(EncryptedDatabase.bookVersionKey), bookVersion);
      // Noted on the worker, whose log is its own: kept in the app's.
      expect([
        for (final (_, words) in ErrorLog.instance.entries.take(
          ErrorLog.instance.entries.length - logged,
        ))
          words,
      ], contains(startsWith(ErrorSteps.oldShapes)));

      bringUpBook(here, today: DateTime.utc(2026, 10, 4));
      expect(rowsOf(s), rowsOf(here));
    });

    test('the book opened is brought up there, then read', () async {
      writeLarge(2100);
      final ledger = await load();
      expect(store!.meta(EncryptedDatabase.bookVersionKey), bookVersion);
      expect(ledger.entries.byId('bare')!.home, 3200);
      expect(ledger.entries.byId('gone')!.account, missingAccountId);
      // Its five, the fee made spending of its own, the 2,100 more; the
      // one with no day set aside.
      expect(ledger.entries.length, 2106);
      expect(ledger.entries.byId('no-day'), isNull);
    });

    test('a step that fails there leaves the whole book as it was', () async {
      writeLarge(10);
      final s = store!;
      final before = rowsOf(s);
      void fails(RowStore store, RowWriter w, DateTime today) =>
          throw StateError('a later step fails');
      final logged = ErrorLog.instance.entries.length;
      await expectLater(
        bringUpBookApart(
          s,
          today: DateTime.utc(2026, 10, 4),
          steps: [...bookSteps, fails],
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'a later step fails',
          ),
        ),
      );
      expect(rowsOf(s), before);
      expect(s.meta(EncryptedDatabase.bookVersionKey), 8);
      expect(s.isOpen, isTrue);
      // What the steps before it noted there is not lost with it (R116-6).
      expect([
        for (final (_, words) in ErrorLog.instance.entries.take(
          ErrorLog.instance.entries.length - logged,
        ))
          words,
      ], contains(startsWith(ErrorSteps.oldShapes)));
    });

    // Review 117, R117-2: a damaged page met there is told as damage, as
    // it was before what the steps noted came back with a throw, so the
    // book's damage handling runs: here, with no keys to make it again
    // from its records, it is set aside whole (D94).
    test('a damaged page met there is told as damage, and the book is set '
        'aside', () async {
      writeLarge(2100);
      store!.close();
      store = null;
      final vault = LedgerVault(
        directory,
        codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
      );
      File('${directory.path}/book.db').renameSync(vault.databaseFile.path);
      final s = store = EncryptedDatabase.open(vault.databaseFile, key);
      expect(s.count, greaterThan(bringUpApartFrom));
      final before = rowsOf(s);
      void damagedPage(RowStore store, RowWriter w, DateTime today) =>
          throw SqliteException(
            extendedResultCode: 11,
            message: 'database disk image is malformed',
          );
      final told = <Object>[];
      final damage = BookDamage(vault, (
        close: () {
          s.close();
          return null;
        },
        damaged: told.add,
        locked: ({bool noSpace = false}) => fail('not locked'),
        ready: (_) => fail('not opened again'),
      ));
      // Counted, not kept anew, when the last problem kept is the same.
      int noted() => ErrorLog.instance.carried
          .where((p) => p.words.startsWith(ErrorSteps.oldShapes))
          .fold(0, (n, p) => n + p.times);
      final notedBefore = noted();
      await expectLater(
        damage.reading(
          bringUpBookApart(
            s,
            today: DateTime.utc(2026, 10, 4),
            steps: [...bookSteps, damagedPage],
          ),
        ),
        throwsA(const StorageUnavailable(StorageProblem.damaged)),
      );
      expect(told, [const StorageUnavailable(StorageProblem.damaged)]);
      expect(s.isOpen, isFalse);
      store = null;
      expect(vault.databaseFile.existsSync(), isFalse);
      final aside = vault.damagedCopies().single;
      // Set aside as it was: the transaction rolled back whole.
      final kept = EncryptedDatabase.open(aside, key);
      addTearDown(kept.close);
      expect(rowsOf(kept), before);
      expect(kept.meta(EncryptedDatabase.bookVersionKey), 8);
      // What the steps before it noted there is kept still (R116-6).
      expect(noted(), greaterThan(notedBefore));
    });
  });
}
