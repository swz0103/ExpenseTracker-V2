import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/app/phone_broker.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/trading.dart'
    show BrokerMinimums;
import 'package:expense_tracker/src/core/ledger/persistence/codec/book_settings_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/record_version.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/repositories/book_settings_repository.dart';
import 'package:expense_tracker/src/core/platform/preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

import '../../../../support/saved_parts.dart';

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

  group('the short names given to stocks (D212)', () {
    test('codec: the row reads back; what is no name is left out, and a '
        'row that cannot be read keeps none', () {
      const names = {'2330': '護國神山', '0050': '大盤'};
      expect(stockNamesKept(stockNamesBody(names)), names);
      expect(jsonDecode(stockNamesBody(names)), {
        'id': stockNamesSettingId,
        'names': names,
        '_v': recordVersion,
      });
      expect(stockNamesKept(null), isEmpty);
      expect(
        stockNamesKept('{"names": {"2330": 5, "0050": "", "2317": "鴻海"}}'),
        {'2317': '鴻海'},
      );
      for (final body in ['{', '[]', '{"names": 3}', '{}']) {
        expect(stockNamesKept(body), isEmpty, reason: body);
      }
    });

    test('a name given is told once and kept; taken away it is gone, and '
        'the broker\'s terms beside it stay', () async {
      final ledger = await reopen();
      expect(ledger.settings.stockNames, isEmpty);
      ledger.settingsCommands.setBroker(mine);
      var told = 0;
      ledger.settings.changes.addListener(() => told++);
      ledger.settingsCommands
        ..nameStock('2330', '護國神山')
        ..nameStock('0050', '大盤')
        ..nameStock('2330', '台積')
        ..nameStock('2330', '台積')
        ..nameStock('2317', null);
      expect(told, 3);
      final again = await reopen(ledger);
      expect(again.settings.stockNames, {'2330': '台積', '0050': '大盤'});
      expect(again.settings.broker, mine);
      again.settingsCommands.nameStock('2330', null);
      final last = await reopen(again);
      expect(last.settings.stockNames, {'0050': '大盤'});
    });

    test('a name kept is a change of the book, so a backup is due', () {
      final batch = WriteBatch(
        stockNames: const {},
        drafts: const {'expense': null},
      );
      expect(batch.onlyDrafts, isFalse);
      expect(WriteBatch(stockNames: const {}).isEmpty, isFalse);
      expect(batch.withLoans((_) => null).stockNames, isEmpty);
      final withAccount = WriteBatch(
        accounts: const [Account('a', '錢包', AccountKind.cash, 0)],
        stockNames: const {'2330': '台積'},
      ).withLoans((_) => null);
      expect(withAccount.stockNames, {'2330': '台積'});
    });

    test('a book read again takes the names of the one read', () {
      final kept = BookSettingsRepository(stockNames: const {'2330': '台積'})
        ..replaceWith(BookSettingsRepository(stockNames: const {'0050': '大盤'}));
      expect(kept.stockNames, {'0050': '大盤'});
    });
  });

  group('看過了 is kept with the fixes (D161)', () {
    final home = AutoFix(
      entry: 'e1',
      kind: AutoFixKind.home,
      on: DateTime.utc(2026, 11, 30),
    );
    final moved = AutoFix(
      entry: 'e2',
      kind: AutoFixKind.moved,
      on: DateTime.utc(2026, 11, 30),
      from: 'closed',
    );

    test('codec: seen written only when seen; a row kept before reads '
        'unseen', () {
      final body = autoFixesBody([home, moved.asSeen]);
      final fixes = (jsonDecode(body) as Map)['fixes'] as List;
      expect((fixes[0] as Map).containsKey('seen'), isFalse);
      expect((fixes[1] as Map)['seen'], isTrue);
      expect(autoFixesKept(body), [home, moved.asSeen]);
      expect(
        autoFixesKept(autoFixesBody([home, moved])).any((f) => f.seen),
        isFalse,
      );
    });

    test('marked seen on the row as kept: a fix written since is kept, and '
        'unseen', () {
      final later = AutoFix(
        entry: 'e3',
        kind: AutoFixKind.fee,
        on: DateTime.utc(2026, 12, 1),
        made: 'e3-fee',
      );
      final body = autoFixesSeenBody(autoFixesBody([home, moved, later]), [
        moved,
      ]);
      expect(autoFixesKept(body), [home, moved.asSeen, later]);
      expect(autoFixesSeenBody(null, [moved]), autoFixesBody(const []));
    });

    test('marked on the ledger, it is kept in the book and survives '
        'reopening; marking again writes nothing', () async {
      final opened = EncryptedDatabase.open(file, key);
      store = opened;
      opened.write(
        (w) =>
            w.put(settingShelf, autoFixSettingId, autoFixesBody([home, moved])),
        counts: false,
      );
      final ledger = await reopen();
      expect(ledger.settings.autoFixes, [home, moved]);
      ledger.settingsCommands.markSeen([moved]);
      expect(ledger.settings.autoFixes, [home, moved.asSeen]);
      final again = await reopen(ledger);
      expect(again.settings.autoFixes, [home, moved.asSeen]);
      final before = store!.row(settingShelf, autoFixSettingId)!.body;
      again.settingsCommands.markSeen([moved.asSeen]);
      again.settingsCommands.markSeen([moved]);
      final third = await reopen(again);
      expect(store!.row(settingShelf, autoFixSettingId)!.body, before);
      expect(third.settings.autoFixes, [home, moved.asSeen]);
    });

    group('R117-1: each fix found by its key, not against every other', () {
      /// [count] fixes of every kind, with and without [AutoFix.made] and
      /// [AutoFix.from], some seen already, and each tenth kept twice.
      List<AutoFix> fixesOf(int count) => [
        for (var i = 0; i < count; i++) ...[
          AutoFix(
            entry: 'e$i',
            kind: AutoFixKind.values[i % AutoFixKind.values.length],
            on: DateTime.utc(2026, 11, 1 + i % 28),
            made: i.isEven ? 'e$i-fee' : null,
            from: i % 3 == 0 ? 'closed' : null,
            seen: i % 7 == 0,
          ),
          if (i % 10 == 0)
            AutoFix(
              entry: 'e$i',
              kind: AutoFixKind.values[i % AutoFixKind.values.length],
              on: DateTime.utc(2026, 11, 1 + i % 28),
              made: i.isEven ? 'e$i-fee' : null,
              from: i % 3 == 0 ? 'closed' : null,
            ),
        ],
      ];

      /// Every third fix kept, seen or not, and fixes that are not kept:
      /// another day, another account named, another record made.
      List<AutoFix> askedOf(List<AutoFix> kept) => [
        for (var i = 0; i < kept.length; i += 3)
          i.isEven ? kept[i] : kept[i].asSeen,
        for (final f in kept.take(50)) ...[
          AutoFix(entry: f.entry, kind: f.kind, on: DateTime.utc(2020)),
          AutoFix(
            entry: f.entry,
            kind: f.kind,
            on: f.on,
            made: f.made,
            from: 'other',
          ),
          AutoFix(entry: f.entry, kind: f.kind, on: f.on, made: 'other'),
        ],
      ];

      // As they were before: each fix against every one asked of.
      (List<AutoFix>, List<AutoFix>) markSeenBefore(
        List<AutoFix> kept,
        List<AutoFix> fixes,
      ) {
        final marked = [
          for (final f in kept)
            if (!f.seen && fixes.any(f.sameFix)) f,
        ];
        return (
          [for (final f in kept) marked.contains(f) ? f.asSeen : f],
          marked,
        );
      }

      String seenBodyBefore(String? body, List<AutoFix> seen) => autoFixesBody([
        for (final f in autoFixesKept(body)) seen.any(f.sameFix) ? f.asSeen : f,
      ]);

      test('the same fixes marked, and the same row, as before', () {
        final kept = fixesOf(3000);
        final asked = askedOf(kept);
        final settings = BookSettingsRepository(autoFixes: kept);
        final marked = settings.markSeen(asked);
        final (keptBefore, markedBefore) = markSeenBefore(kept, asked);
        expect(marked, markedBefore);
        expect(settings.autoFixes, keptBefore);
        expect(marked, isNotEmpty);
        expect(settings.markSeen(asked), isEmpty);

        final body = autoFixesBody(kept);
        expect(autoFixesSeenBody(body, marked), seenBodyBefore(body, marked));
        expect(autoFixesSeenBody(body, asked), seenBodyBefore(body, asked));
      });

      // How long it takes is gated in test/perf/seen_fixes_gate_test.dart.
      test('20,000 fixes marked seen at once: every one not seen yet', () {
        final kept = fixesOf(20000);
        final settings = BookSettingsRepository(autoFixes: kept);
        final marked = settings.markSeen(kept);
        final written = autoFixesSeenBody(autoFixesBody(kept), marked);
        expect(settings.autoFixes.every((f) => f.seen), isTrue);
        expect(autoFixesKept(written), settings.autoFixes);
        expect(marked, [
          for (final f in kept)
            if (!f.seen) f,
        ]);
      });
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

  test('a backup carries the terms and the short names of stocks to '
      'another phone', () async {
    final ledger = await reopen();
    ledger.settingsCommands
      ..setBroker(mine)
      ..nameStock('2330', '台積');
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
    expect(restored.settings.stockNames, {'2330': '台積'});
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

  group('the phone keeps a copy (FIX-R53)', () {
    Future<Preferences> phone([String? kept]) async {
      final prefs = File('${directory.path}/preferences.json');
      if (kept != null) prefs.writeAsStringSync(kept);
      final opened = await keptIn(Preferences(), directory);
      addTearDown(() => opened.saved);
      return opened;
    }

    /// Writes a backup of the open book and restores it into a new one.
    Future<Ledger> backupThen(Future<void> Function() meanwhile) async {
      final keys = (await KeyringCodec(
        kdf: PasswordKdf.insecureForTests,
      ).create('backup password')).unlocked;
      final backup = File('${directory.path}/old.etbk');
      await LedgerBackup.write(
        store: store!,
        keys: keys,
        file: backup,
        backupId: 'old',
        createdAt: now,
      );
      await meanwhile();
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
      return SqlLedgerDataSource(into, clock: clock()).load();
    }

    test('R80-P1: restoring a backup made before the move keeps the '
        "phone's terms, not 6折", () async {
      final ledger = await reopen();
      final prefs = await phone(
        '{"brokerDiscount": 2800, "minimumFee": 10, "oddLotMinimumFee": 0}',
      );
      final restored = await backupThen(() async {
        PhoneBroker(ledger, prefs).keepInStep();
        expect(ledger.settings.broker, mine);
        await reopen(ledger);
      });
      expect(restored.settings.brokerKept, isFalse);
      // The phone still has them, as the book's copy.
      expect(prefs.phoneBroker, mine);
      expect(prefs.brokerFromBook, isTrue);
      PhoneBroker(restored, prefs).keepInStep();
      expect(restored.settings.broker, mine);
      expect(restored.settings.brokerKept, isTrue);
    });

    test('3.4: terms an older version kept on the phone, moved into the '
        "app's own file, are still taken by a backup restored from before "
        'D146, at any later start', () async {
      final ledger = await reopen();
      // An older version's file, moved at this version's first start.
      await phone(
        '{"brokerDiscount": 2800, "minimumFee": 10, "oddLotMinimumFee": 0}',
      );
      final app = jsonDecode(
        File('${directory.path}/settings/app.json').readAsStringSync(),
      );
      expect(app, containsPair('brokerDiscount', 2800));
      // A later start reads the moved file, not the old one again.
      final later = await phone();
      expect(later.phoneBroker, mine);
      final restored = await backupThen(() async {
        await reopen(ledger);
      });
      expect(restored.settings.brokerKept, isFalse);
      PhoneBroker(restored, later).keepInStep();
      expect(restored.settings.broker, mine);
      expect(restored.settings.brokerKept, isTrue);
    });

    test("a change made in the book is copied to the phone; a restored "
        "book's own terms win over the phone's copy", () async {
      final ledger = await reopen();
      ledger.settingsCommands.setBroker(mine);
      final prefs = await phone();
      final restored = await backupThen(() async {
        final step = PhoneBroker(ledger, prefs)..keepInStep();
        expect(prefs.phoneBroker, mine);
        ledger.settingsCommands.setBroker(mine.copyWith(discount: 5000));
        step.keepInStep();
        expect(prefs.phoneBroker?.discount, 5000);
        await reopen(ledger);
      });
      PhoneBroker(restored, prefs).keepInStep();
      expect(restored.settings.broker, mine);
      expect(prefs.phoneBroker, mine);
    });

    test('R80 #7: terms an older app changed on the phone win when this '
        'version opens again', () async {
      final ledger = await reopen();
      ledger.settingsCommands.setBroker(mine);
      final prefs = await phone();
      PhoneBroker(ledger, prefs).keepInStep();
      await prefs.saved;
      // The older app rewrites the preferences with the keys it knows.
      final older = await phone('{"brokerDiscount": 2000, "minimumFee": 10}');
      expect(older.brokerFromBook, isFalse);
      PhoneBroker(ledger, older).keepInStep();
      expect(ledger.settings.broker.discount, 2000);
      // Marked the book's copy only once the book's write is kept.
      expect(older.brokerFromBook, isFalse);
      final again = await reopen(ledger);
      expect(older.brokerFromBook, isTrue);
      expect(again.settings.broker.discount, 2000);
      // Unchanged in the older app: the book's own stay.
      expect(
        again.settingsCommands.adoptFromPhone(
          older.phoneBroker,
          changedElsewhere: true,
        ),
        isFalse,
      );
    });

    test('R83-5: terms brought in again after a reset once their write '
        'was kept; a refused write is not tried again', () async {
      final disk = _Disk();
      final ledger = disk.empty();
      final prefs = await phone('{"brokerDiscount": 2800, "minimumFee": 10}');
      final step = PhoneBroker(ledger, prefs);
      ledger.settings.changes.addListener(step.keepInStep);
      step.keepInStep();
      expect(await ledger.keptAll(), isTrue);
      expect(disk.brokers, [2800]);
      // A reset (重設範例資料) leaves the book without terms: brought again.
      ledger.resetTo(disk.empty());
      expect(ledger.settings.broker.discount, 2800);
      expect(await ledger.keptAll(), isTrue);
      expect(disk.brokers, [2800, 2800]);
      // A refused write reads the book again, without terms: not tried
      // again this opening, and the phone keeps its copy.
      disk.refuse = 1;
      ledger.resetTo(disk.empty());
      expect(await ledger.keptAll(), isFalse);
      expect(ledger.settings.brokerKept, isFalse);
      expect(await ledger.keptAll(), isTrue);
      expect(disk.brokers, [2800, 2800]);
      expect(prefs.phoneBroker?.discount, 2800);
      PhoneBroker(ledger, null).keepInStep();
      expect(ledger.settings.brokerKept, isFalse);
    });

    test('R85-5: terms changed while the first adoption is written are '
        'kept, and the phone takes them', () async {
      final disk = _Disk();
      final ledger = disk.empty();
      final prefs = await phone('{"brokerDiscount": 2800, "minimumFee": 10}');
      expect(prefs.brokerFromBook, isFalse);
      final step = PhoneBroker(ledger, prefs);
      ledger.settings.changes.addListener(step.keepInStep);
      step.keepInStep();
      expect(ledger.settings.broker.discount, 2800);
      // Before the adoption's write is kept, the person sets their own.
      ledger.settingsCommands.setBroker(mine);
      expect(await ledger.keptAll(), isTrue);
      expect(await ledger.keptAll(), isTrue);
      expect(ledger.settings.broker, mine);
      expect(prefs.phoneBroker, mine);
      expect(prefs.brokerFromBook, isTrue);
      // Opened again: the book's, not the phone's old 2800.
      final next = disk.empty(broker: mine);
      PhoneBroker(next, prefs).keepInStep();
      expect(next.settings.broker, mine);
    });

    test("R83-5: an older app's change whose write is refused stays on the "
        'phone', () async {
      final disk = _Disk();
      final ledger = disk.empty(broker: mine);
      final prefs = await phone('{"brokerDiscount": 2000, "minimumFee": 10}');
      expect(prefs.brokerFromBook, isFalse);
      disk.refuse = 1;
      final step = PhoneBroker(ledger, prefs);
      ledger.settings.changes.addListener(step.keepInStep);
      step.keepInStep();
      expect(await ledger.keptAll(), isFalse);
      // Read again: the book's own terms, and the phone still the older
      // app's, to be brought in at the next opening.
      expect(ledger.settings.broker, mine);
      expect(prefs.phoneBroker?.discount, 2000);
      expect(prefs.brokerFromBook, isFalse);
      final next = disk.empty(broker: mine);
      PhoneBroker(next, prefs).keepInStep();
      expect(next.settings.broker.discount, 2000);
    });
  });
}

/// Keeps the broker terms written, refusing the next [refuse] writes; a
/// book read again holds the terms it was made with.
final class _Disk implements LedgerDataSource {
  final brokers = <int>[];
  var refuse = 0;
  BrokerSettings? _reads;

  Ledger empty({BrokerSettings? broker}) {
    _reads = broker;
    return Ledger(
      today: DateTime(2026, 12),
      accounts: const [],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      settings: BookSettingsRepository(broker: broker),
      dataSource: this,
    );
  }

  @override
  Future<void> keep(WriteBatch batch) async {
    await Future<void>.delayed(Duration.zero);
    if (refuse > 0) {
      refuse--;
      throw const DataSourceException('disk full');
    }
    if (batch.broker case final b?) brokers.add(b.discount);
  }

  @override
  Future<Ledger> load() async => empty(broker: _reads);
}
