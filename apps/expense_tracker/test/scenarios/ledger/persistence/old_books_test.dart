import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/book_migrations.dart';
import 'package:expense_tracker/src/core/ledger/persistence/market_rows.dart'
    show marketRowsOf, marketShelf;
import 'package:expense_tracker/src/core/ledger/persistence/market_sync.dart'
    show readMarketRows;
import 'package:expense_tracker/src/core/ledger/persistence/record_version.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/features/entries/model/compose_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';

import '../../../support/book_records.dart';

/// A book and a backup kept by each version of the app, byte for byte as
/// it wrote them, must open in this one and hold the same records
/// (docs/architecture/storage.md). One kept per minor version is
/// checked on every change; `MAKE_FIXTURES=1` writes the one for this
/// version.
const _books = 'test/fixtures/books';
const _password = 'fixture password';
final _clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 4, 4)));
final _receipt = utf8.encode('a receipt photo, sealed as the app keeps it');

/// The codec the app opens books with (`bootstrap.dart`).
KeyringCodec _codec() => KeyringCodec(minimumPassword: 6);

/// The record version of the books kept before records.json said it.
const _recordVersionBefore = {'0.17.0': 2, '0.18.0': 2};

String _appVersion() {
  final line = File('pubspec.yaml')
      .readAsLinesSync()
      .firstWhere((l) => l.startsWith('version:'));
  return line.substring('version:'.length).trim().split('+').first;
}

Future<Ledger> _load(EncryptedDatabase store) =>
    SqlLedgerDataSource(store, clock: _clock).load();

void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('old-books-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  test('each minor version keeps a book for later versions to open', () {
    // A release without one could change the format unnoticed. A format
    // change raises the minor version at least, so one book
    // per minor version is enough; a fix (0.20.1) writes none.
    final current = _appVersion();
    final minor = current.substring(0, current.lastIndexOf('.'));
    expect(
      Directory(_books).listSync().whereType<Directory>().any(
        (d) => d.uri.pathSegments
            .where((s) => s.isNotEmpty)
            .last
            .startsWith('$minor.'),
      ),
      isTrue,
      reason:
          'run MAKE_FIXTURES=1 flutter test '
          'test/scenarios/ledger/persistence/old_books_test.dart',
    );
  }, skip: Platform.environment['MAKE_FIXTURES'] != null);

  for (final dir
      in Directory(_books).existsSync()
          ? (Directory(_books).listSync().whereType<Directory>().toList()
              ..sort((a, b) => a.path.compareTo(b.path)))
          : <Directory>[]) {
    final version = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final written =
        (jsonDecode(
          File('${dir.path}/records.json').readAsStringSync(),
        ) as Map<String, Object?>).map(
          (k, v) => MapEntry(k, [for (final s in v! as List) s as String]),
        );
    // Through this version's own upgrade steps, and book step 8's first
    // months: a record whose shape changed since compares equal, and the
    // kept file is never edited.
    // The market rows, kept since 0.23 (closes, a price typed by hand):
    // compared apart, as a book before kept none in its file.
    final market = written.remove(_marketKey);
    // The savings goals, kept since 0.23: a book before has none.
    written
      ..putIfAbsent('goals', () => [])
      ..putIfAbsent('order of goals', () => [])
      // Nor any purchase read from outside it, kept since then too.
      ..putIfAbsent('captures', () => [])
      ..putIfAbsent('order of captures', () => [])
      // Nor a short name given to a stock.
      ..putIfAbsent('stock names', () => []);
    // As the book read is compared: a trashed entry without the count of
    // time the book gives it as it opens, which a book kept since review
    // 139 lists too.
    final expected = canonicalRecords(
      withFirstAskedMonths(
        upgradeRecords(written, switch (written[recordVersionKey]) {
          [final v] => int.parse(v),
          _ => _recordVersionBefore[version]!,
        }),
      ),
    );

    test('the book kept by $version opens with its password', () async {
      final copy = Directory('${scratch.path}/vault')..createSync();
      for (final f in Directory('${dir.path}/vault').listSync()) {
        if (f is File) f.copySync('${copy.path}/${f.uri.pathSegments.last}');
      }
      final open = await LedgerVault(
        copy,
        codec: _codec(),
      ).unlockWithPassword(_password);
      addTearDown(open.close);
      expect(canonicalRecords(bookRecords(await _load(open.store))), expected);
      if (market != null) expect(_marketLines(open.store), market);
      // Brought up to this version as it opened, and the same once read
      // again from what the steps wrote.
      expect(open.store.meta(EncryptedDatabase.bookVersionKey), bookVersion);
      expect(canonicalRecords(bookRecords(await _load(open.store))), expected);
    });

    test('the backup kept by $version restores the same book', () async {
      final file = File('${dir.path}/backup.etbk');
      final header = await LedgerBackup.readHeader(file);
      // A backup since the keyrings it carries were exported (no password
      // slot, which a short password would let anyone guess offline)
      // opens with the book's recovery code, kept beside it; one before,
      // with the password.
      final recovery = File('${dir.path}/$_recoveryFile');
      final keys = recovery.existsSync()
          ? await _codec().unlockWithRecovery(
              header.keyring,
              recovery.readAsStringSync().trim(),
            )
          : await _codec().unlockWithPassword(header.keyring, _password);
      final into = EncryptedDatabase.open(
        File('${scratch.path}/restored.db'),
        StorageKey.random(),
      );
      addTearDown(into.close);
      final files = <String, List<int>>{};
      await LedgerBackup.restore(
        file: file,
        keys: keys,
        into: into,
        accept: SqlLedgerDataSource.check,
        onFile: (name, bytes) async => files[name] = bytes,
      );
      expect(canonicalRecords(bookRecords(await _load(into))), expected);
      if (market != null) expect(_marketLines(into), market);
      expect(into.meta(EncryptedDatabase.bookVersionKey), bookVersion);
      expect(canonicalRecords(bookRecords(await _load(into))), expected);
      // Since version 6 a photo is carried as the app keeps it, sealed.
      expect(
        {
          for (final MapEntry(:key, :value) in files.entries)
            key: header.version < 6
                ? value
                : await (await FileBox.derive(
                    keys,
                    FileBox.receipts,
                  )).open(key, value),
        },
        {'r1.etr': _receipt},
      );
    });
  }

  test('a kept record is brought up by the upgrade steps alone', () {
    const kept = {
      recordVersionKey: ['2'],
      'accounts': ['{"opening":50000,"id":"bank"}'],
      'order of accounts': ['bank'],
    };
    // A later version renames a field and adds the step for it.
    Map<String, Object?> rename(String collection, Map<String, Object?> json) =>
        (json['_v']! as int) < 3 && collection == 'account'
        ? ({...json, 'start': json['opening']}..remove('opening'))
        : json;
    expect(upgradeRecords(kept, 2, upgrade: rename), {
      'accounts': ['{"id":"bank","start":50000}'],
      'order of accounts': ['bank'],
    });
    // Without it the record stays as it was written, and so differs from
    // what the later version writes.
    expect(upgradeRecords(kept, 2, upgrade: (_, json) => json)['accounts'], [
      '{"id":"bank","opening":50000}',
    ]);
  });

  test('writes the book and backup this version keeps', () async {
    final out = Directory('$_books/${_appVersion()}');
    if (out.existsSync()) out.deleteSync(recursive: true);
    final vaultDir = Directory('${out.path}/vault')
      ..createSync(recursive: true);
    final (open, recoveryCode) = await LedgerVault(
      vaultDir,
      codec: _codec(),
    ).create(_password);
    final source = SqlLedgerDataSource(open.store, clock: _clock);
    final live = await source.load();
    _fill(live);
    await live.settled;
    expect(live.problem.value, isNull);
    await _fillMarket(open.store, source);
    File('${out.path}/$_recoveryFile').writeAsStringSync(recoveryCode);
    File('${out.path}/records.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        recordVersionKey: ['$recordVersion'],
        ...bookRecords(live),
        _marketKey: _marketLines(open.store),
      }),
    );
    final box = await FileBox.derive(open.keys, FileBox.receipts);
    final receipt = File('${scratch.path}/r1.etr')
      ..writeAsBytesSync(await box.seal('r1.etr', _receipt));
    await LedgerBackup.write(
      store: open.store,
      keys: open.keys,
      file: File('${out.path}/backup.etbk'),
      backupId: 'fixture-$version',
      createdAt: DateTime.utc(2026, 10, 4, 4),
      files: {'r1.etr': receipt},
    );
    open.close();
  }, skip: Platform.environment['MAKE_FIXTURES'] == null);
}

/// The file beside a kept book holding its recovery code, which opens
/// its backup: a made-up book's, written in the clear on purpose.
const _recoveryFile = 'recovery.txt';

/// The key of the market rows in a kept book's records.json.
const _marketKey = 'market';

/// What the market rows of [store] hold, one line a figure, sorted: the
/// closes fetched with their days, and the prices typed by hand with
/// theirs.
List<String> _marketLines(EncryptedDatabase store) {
  final m = readMarketRows(marketRowsOf(store));
  String day(DateTime? d) => d == null ? '-' : '${BusinessDate.of(d)}';
  return [
    for (final MapEntry(:key, :value) in m.prices.entries)
      'close $key $value ${day(m.days[key])}',
    for (final MapEntry(:key, :value) in m.typed.entries)
      'typed $key ${value.price} ${day(value.on)}',
  ]..sort();
}

/// A close fetched for one stock, as the market rows keep it, and a
/// price typed by hand for another the sources have none of.
Future<void> _fillMarket(
  EncryptedDatabase store,
  SqlLedgerDataSource source,
) async {
  store.write(
    (w) => w.put(
      marketShelf,
      'quotes',
      jsonEncode({
        'prices': {'2330': 612.5},
        'days': {'2330': '2026-10-03T00:00:00.000Z'},
        'on': '2026-10-03T00:00:00.000Z',
      }),
    ),
    counts: false,
  );
  await source.typeClose('6799', 48.35);
}

/// The version being written, for the backup's id.
final version = _appVersion();

/// Every kind of record the book keeps, each in its less usual forms too.
void _fill(Ledger live) {
  final day = DateTime.utc(2026, 10, 4);
  DateTime ago(int days) => day.subtract(Duration(days: days));
  live.entryCommands.addAll(
    const [],
    accounts: [
      const Account('bank', '銀行', AccountKind.bank, 50000),
      const Account('cash', '現金', AccountKind.cash, 2000, icon: 'wallet'),
      const Account(
        'card',
        '信用卡',
        AccountKind.card,
        0,
        closingDay: 20,
        dueDay: 5,
        limit: 80000,
      ),
      const Account('usd', '美元', AccountKind.bank, 10000, currency: 'USD'),
      const Account('ann', '阿安', AccountKind.receivable, 0),
      const Account('old', '舊帳戶', AccountKind.cash, 0, archived: true),
      // Added owing what no bill had taken yet.
      Account(
        'late-card',
        '後來加的卡',
        AccountKind.card,
        -3000,
        closingDay: 7,
        dueDay: 23,
        unbilledOpening: (owed: 2400, on: day),
      ),
    ],
    categories: [
      Category('飲食', 'food', 0xFFD08B5B),
      Category('早餐', 'food', 0xFFD08B5B, parent: '飲食'),
      Category('居家', 'home', 0xFF5C9A83),
      // Its spending is left out of the whole budget.
      Category('定期定額', 'chartCandle', 0xFF5A6FA8, outsideBudget: true),
      Category('舊分類', 'other', 0xFF888888, archived: true),
      Category('薪水', 'salary', 0xFF2F7A65, income: true),
      // Called 其他支出 until it was renamed.
      Category('雜項', 'other', 0xFF7D7F86, standsFor: [feeCategory]),
    ],
  );
  final c = live.entryCommands;
  Entry e(
    String id,
    int days,
    EntryType type,
    int amount, {
    String account = 'bank',
    String? to,
    String category = '',
    String note = '',
    String merchant = '',
    List<String> tags = const [],
    int installments = 1,
    String? holding,
    int shares = 0,
    int? received,
  }) => Entry(
    id: id,
    date: ago(days),
    type: type,
    amount: amount,
    account: account,
    to: to,
    category: category,
    note: note,
    merchant: merchant,
    tags: tags,
    installments: installments,
    holding: holding,
    shares: shares,
    received: received,
  );
  c
    ..add(
      e(
        'lunch',
        1,
        EntryType.expense,
        120,
        category: '早餐',
        merchant: '早餐店',
        tags: ['家用'],
        note: '蛋餅',
      ),
      receipt: 'r1.etr',
    )
    ..add(e('pay', 3, EntryType.income, 52000, category: '薪水'))
    ..add(e('move', 2, EntryType.transfer, 1000, to: 'cash'))
    ..add(e('fx', 5, EntryType.transfer, 3210, to: 'usd', received: 10000))
    ..add(
      e(
        'tv',
        20,
        EntryType.expense,
        10001,
        account: 'card',
        category: '居家',
        installments: 3,
      ),
    )
    ..add(e('buy', 30, EntryType.buy, 60000, holding: '2330', shares: 100))
    ..add(e('sell', 10, EntryType.sell, 33000, holding: '2330', shares: 50))
    ..add(e('div', 8, EntryType.dividend, 450, holding: '2330'))
    ..add(e('gone', 4, EntryType.expense, 80, category: '飲食'));
  c.save([
    Entry(
      id: 'meal',
      date: ago(6),
      type: EntryType.expense,
      amount: 600,
      account: 'bank',
      category: '飲食',
      group: 'g1',
    ),
    Entry(
      id: 'meal-ann',
      date: ago(6),
      type: EntryType.transfer,
      amount: 300,
      account: 'bank',
      to: 'ann',
      category: '',
      group: 'g1',
    ),
  ]);
  c.remove('gone');
  // 過往投資: shares bought on a day not remembered, and a buy before a
  // split with the shares the split added beside it.
  Entry past(
    String id,
    DateTime on,
    EntryType type,
    int shares, {
    int amount = 0,
    bool split = false,
    EntryMark? mark,
  }) => Entry(
    id: id,
    date: on,
    type: type,
    amount: amount,
    account: pastInvestmentsId,
    category: type == EntryType.buy ? investmentCategory : dividendCategory,
    holding: mark == null ? '0050' : '00878',
    shares: shares,
    split: split,
    mark: mark,
  );
  c.save([
    past(
      'past-undated',
      DateTime.utc(2025, 12, 31),
      EntryType.buy,
      3000,
      amount: 56400,
      mark: EntryMark.undated,
    ),
    past(
      'past-0050',
      DateTime.utc(2023, 5, 10),
      EntryType.buy,
      200,
      amount: 27640,
    ),
    past(
      'past-0050-split',
      DateTime.utc(2025, 6, 18),
      EntryType.dividend,
      600,
      split: true,
    ),
  ]);
  // A few shares at a price the amount, cut to the dollar, does not tell.
  c.add(
    Entry(
      id: 'few',
      date: ago(9),
      type: EntryType.buy,
      amount: 289,
      account: 'bank',
      holding: '0050',
      shares: 3,
      price: 96.35,
    ),
  );
  // Bought and sold on one day, at the tax a day trade pays.
  c
    ..add(e('day-buy', 11, EntryType.buy, 50050, holding: '2881', shares: 500))
    ..add(
      Entry(
        id: 'day-sell',
        date: ago(11),
        type: EntryType.sell,
        amount: 50400,
        account: 'bank',
        holding: '2881',
        shares: 500,
        fee: 20,
        tax: 75,
        dayTrade: true,
      ),
    );
  // A split purchase and its refund, the refund in the trash:
  // later versions bring it back with its share.
  c.add(
    Entry(
      id: 'shoes',
      date: ago(7),
      type: EntryType.expense,
      amount: 1000,
      account: 'bank',
      category: '飲食',
      parts: const [('飲食', 600), ('居家', 400)],
      tags: const ['家用'],
    ),
  );
  c.add(
    Entry(
      id: 'shoes-back',
      date: ago(6),
      type: EntryType.income,
      amount: 500,
      account: 'bank',
      category: '飲食',
      parts: const [('飲食', 300), ('居家', 200)],
      tags: const ['家用'],
      refundOf: 'shoes',
    ),
  );
  c.remove('shoes-back');
  live.budgetCommands
    ..setBudget(allSpending, 30000, warning: 90, carry: true, investing: true)
    ..setBudget('飲食', 6000)
    ..setBudget('#家用', 3000)
    ..setBudget(allInvesting, 8000);
  live.recurringCommands
    ..saveRecurring(
      Recurring(
        id: 'rent',
        name: '房租',
        amount: 12500,
        day: 1,
        account: 'bank',
        category: '居家',
        auto: true,
        start: DateTime.utc(2026, 1, 1),
      ),
    )
    ..saveRecurring(
      Recurring(
        id: 'gym',
        name: '健身房',
        amount: 990,
        day: 15,
        account: 'card',
        category: '居家',
        unit: RepeatUnit.week,
        every: 2,
        start: DateTime.utc(2026, 9, 1),
        active: false,
      ),
    )
    // Moved from the 20th to the 8th since September's was due.
    ..saveRecurring(
      Recurring(
        id: 'phone',
        name: '電話費',
        amount: 499,
        day: 8,
        account: 'bank',
        category: '居家',
        start: DateTime.utc(2026, 9, 8),
        earlierDays: {DateTime.utc(2026, 9, 20)},
        scheduledFrom: DateTime.utc(2026, 10, 1),
      ),
    );
  live.goalCommands
    ..save(
      Goal(
        id: 'trip',
        name: '東京旅行',
        icon: 'plane',
        color: 0xFF5B8DB8,
        target: 60000,
        since: DateTime.utc(2026, 5),
        due: DateTime.utc(2027, 3),
        opening: 5000,
      ),
    )
    ..put('trip', 5000, on: ago(30))
    ..put('trip', -800)
    ..save(
      Goal(
        id: 'camera',
        name: '二手相機',
        icon: 'camera',
        color: 0xFF888888,
        target: 18000,
        since: DateTime.utc(2026, 1),
        opening: 18000,
      ),
    )
    ..setClosed('camera', closed: true);
  Capture heard(String id, int minute, {String from = 'cathay'}) => Capture(
    id: id,
    amount: 75,
    at: DateTime.utc(2026, 10, 3, 16, minute),
    merchant: from == 'cathay' ? 'SPOTIFY*MEMBER' : '',
    lastFour: '1234',
    sources: [CaptureSource(id, from)],
  );
  live.captureCommands
    ..hear([
      heard('waiting', 0),
      heard('wallet', 2, from: 'wallet'),
      heard('left', 30),
      heard('mail', 45, from: 'cathayMail').asUnverified(),
      // Two trades a broker's mail told of, not booked yet: one with no
      // more than it must say, one with all it may.
      Capture.traded(
        id: 'statement.0',
        at: DateTime.utc(2026, 10, 2),
        trade: const CaptureTrade(
          sell: false,
          name: '範例電子',
          shares: 3,
          amount: 289,
        ),
        text: '範例電子 3 股',
        sources: const [CaptureSource('statement.0', 'cathayTrades')],
      ),
      Capture.traded(
        id: 'statement.1',
        at: DateTime.utc(2026, 10, 2),
        trade: CaptureTrade(
          sell: true,
          name: '測試金控',
          code: '9902',
          shares: 300,
          price: 51.05,
          amount: 15315,
          fee: 20,
          tax: 22,
          dayTrade: true,
          agrees: false,
          settles: DateTime.utc(2026, 10, 6),
        ),
        text: '測試金控 300 股',
        sources: const [CaptureSource('statement.1', 'cathayTrades')],
      ),
    ])
    ..ignore(['left']);
  // A form put aside as the entry form keeps it, with a share for someone.
  live.attachmentCommands.setDraft(
    'expense',
    ComposeDraft(
      e('draft', 0, EntryType.expense, 99, category: '飲食'),
      lent: const [('ann', 40)],
    ).toJson(),
  );
}
