import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/trading.dart'
    show BrokerMinimums;
import 'package:expense_tracker/src/core/ledger/persistence/codec/book_settings_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/record_version.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

/// D146: the broker's terms are the book's, kept on its settings shelf,
/// so a backup carries them; the phone's old preference is brought in once.
void main() {
  late Directory directory;
  late File file;
  final key = StorageKey.random();
  final now = DateTime.utc(2026, 12, 1, 4);
  EncryptedDatabase? store;

  Clock clock() => FixedClock(UtcInstant(now));

  Future<Ledger> reopen([Ledger? ledger]) async {
    if (ledger != null) {
      await ledger.settled;
      expect(ledger.problem.value, isNull);
    }
    store?.close();
    final opened = EncryptedDatabase.open(file, key);
    store = opened;
    return SqlLedgerDataSource(opened, clock: clock()).load();
  }

  setUp(() {
    directory = Directory.systemTemp.createTempSync('bookSettings-');
    file = File('${directory.path}/ledger.db');
  });

  tearDown(() {
    store?.close();
    store = null;
    directory.deleteSync(recursive: true);
  });

  const mine = BrokerSettings(
    discount: 2800,
    minimums: BrokerMinimums(boardLot: 10, oddLot: 0),
  );

  group('codec', () {
    test('round trip, a missing field standard, a figure held to range', () {
      expect(brokerSettingsFromJson(brokerSettingsToJson(mine)), mine);
      expect(brokerSettingsFromJson(const {}), BrokerSettings.standard);
      expect(
        brokerSettingsFromJson(const {'discount': 0, 'minimumFee': -3}),
        const BrokerSettings(
          discount: 1,
          minimums: BrokerMinimums(boardLot: 0),
        ),
      );
      expect(
        () => brokerSettingsFromJson(const {'discount': '28'}),
        throwsFormatException,
      );
    });

    test('a backup row is checked: a wrong kind is refused, a later '
        'version let through', () {
      SqlLedgerDataSource.check(
        settingShelf,
        brokerSettingId,
        jsonEncode({...brokerSettingsToJson(mine), '_v': recordVersion}),
      );
      expect(
        () => SqlLedgerDataSource.check(
          settingShelf,
          brokerSettingId,
          '{"minimumFee": true}',
        ),
        throwsFormatException,
      );
      SqlLedgerDataSource.check(
        settingShelf,
        brokerSettingId,
        '{"_v": ${recordVersion + 1}, "minimumFee": true}',
      );
    });
  });

  test('a book starts with the standard terms; set, they come back', () async {
    final ledger = await reopen();
    expect(ledger.settings.broker, BrokerSettings.standard);
    expect(ledger.settings.brokerKept, isFalse);
    ledger.settingsCommands.setBroker(mine);
    final again = await reopen(ledger);
    expect(again.settings.broker, mine);
    expect(again.settings.brokerKept, isTrue);
  });

  test('a field a later version wrote is kept when this one writes the '
      'terms again', () async {
    final opened = EncryptedDatabase.open(file, key);
    store = opened;
    opened.write(
      (w) => w.put(
        settingShelf,
        brokerSettingId,
        jsonEncode({
          ...brokerSettingsToJson(mine),
          'etfDiscount': 1000,
          '_v': recordVersion,
        }),
      ),
      counts: false,
    );
    final ledger = await reopen();
    expect(ledger.settings.broker, mine);
    ledger.settingsCommands.setBroker(mine.copyWith(discount: 5000));
    await reopen(ledger);
    final row = store!.row(settingShelf, brokerSettingId)!;
    final json = jsonDecode(row.body) as Map<String, Object?>;
    expect(json['etfDiscount'], 1000);
    expect(json['discount'], 5000);
  });

  test('a backup carries the terms to another phone', () async {
    final ledger = await reopen();
    ledger.settingsCommands.setBroker(mine);
    await ledger.settled;
    final keys = (await KeyringCodec(
      kdf: PasswordKdf.insecureForTests,
    ).create('backup password')).unlocked;
    final backup = File('${directory.path}/b.etbk');
    await LedgerBackup.write(
      store: store!,
      keys: keys,
      file: backup,
      backupId: 'b',
      createdAt: now,
    );
    final into = EncryptedDatabase.open(
      File('${directory.path}/into.db'),
      StorageKey.random(),
    );
    addTearDown(into.close);
    await LedgerBackup.restore(
      file: backup,
      keys: keys,
      into: into,
      accept: SqlLedgerDataSource.check,
    );
    SqlLedgerDataSource.checkRestored(into);
    final restored = await SqlLedgerDataSource(into, clock: clock()).load();
    expect(restored.settings.broker, mine);
  });

  test("the phone's old preference is brought in once; the book's own "
      'terms win after that', () async {
    final ledger = await reopen();
    expect(ledger.settingsCommands.adoptFromPhone(null), isFalse);
    expect(ledger.settings.brokerKept, isFalse);
    expect(ledger.settingsCommands.adoptFromPhone(mine), isTrue);
    expect(ledger.settings.broker, mine);
    final again = await reopen(ledger);
    expect(again.settings.broker, mine);
    // Another phone's preference does not write over the book's.
    expect(
      again.settingsCommands.adoptFromPhone(BrokerSettings.standard),
      isFalse,
    );
    expect(again.settings.broker, mine);
  });
}
