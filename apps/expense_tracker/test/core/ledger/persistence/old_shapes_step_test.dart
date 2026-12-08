import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/journal/old_shapes.dart';
import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/book_settings_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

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
    // JRN-09: on the archived 找不到的帳戶, an empty NT$ bank account.
    expect(of('gone').account, missingAccountId);
    final missing = ledger.account(missingAccountId);
    expect(
      (missing.name, missing.archived, missing.currency, missing.opening),
      ('找不到的帳戶', true, 'TWD', 0),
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
}
