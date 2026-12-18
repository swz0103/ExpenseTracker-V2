/// What the phone around the book changes, end to end on the real
/// encrypted store: the time zone it is in moves "today", and with it
/// what is 預定, what a new entry is dated and what the home screen
/// widget is handed; and a ledger locked after a while away opens again,
/// with its password only, holding all it held.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/platform/away_clock.dart';
import 'package:expense_tracker/src/core/platform/lock_gate.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/core/widgets/entry_tile.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:expense_tracker/src/features/overview/model/home_widget.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:expense_tracker/src/features/overview/ui/overview.dart'
    show widgetBookOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

/// The phone's clock, in whatever time zone the phone is set to: a
/// flight moves [offset], not the instant.
final class _Phone implements Clock {
  _Phone(this.at, this.offset);

  DateTime at;
  Duration offset;

  @override
  UtcInstant now() => UtcInstant(at);

  @override
  BusinessDate today() => BusinessDate.of(at.add(offset));
}

const _taipei = Duration(hours: 8);
const _losAngeles = Duration(hours: -7);

void main() {
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('phone-'));
  tearDown(() => directory.deleteSync(recursive: true));

  group('the time zone', () {
    // 20:00 UTC on 4 October: 04:00 on the 5th in Taipei, still 13:00 on
    // the 4th in Los Angeles.
    late _Phone phone;
    late Ledger ledger;
    late EncryptedDatabase store;

    setUp(() async {
      phone = _Phone(DateTime.utc(2026, 10, 4, 20), _taipei);
      store = EncryptedDatabase.open(
        File('${directory.path}/ledger.db'),
        StorageKey.random(),
      );
      ledger = await SqlLedgerDataSource(store, clock: phone).load();
      ledger.accountCommands.addAccount(
        const Account('bank', '銀行', AccountKind.bank, 10000),
      );
    });
    tearDown(() => store.close());

    /// Lands in [zone], and the app comes back to the front.
    void fly(Duration zone) {
      phone.offset = zone;
      ledger.checkDay();
    }

    Entry breakfast(DateTime day) => Entry(
      id: 'breakfast',
      date: day,
      type: EntryType.expense,
      amount: 120,
      account: 'bank',
      category: '其他支出',
    );

    test('flown back across a day, what was written today is 預定 until '
        'that day comes where the phone is; flown home it counts again', () {
      expect(ledger.today, DateTime.utc(2026, 10, 5));
      // Written in Taipei as the composer dates it: today there.
      final form = ComposeForm(ledger, type: EntryType.expense);
      expect(form.date, DateTime.utc(2026, 10, 5));
      ledger.entryCommands.add(breakfast(form.date));
      expect(ledger.balanceService.balance('bank'), 10000 - 120);
      expect(ledger.reportService.spentOn(DateTime.utc(2026, 10, 5)), 120);

      fly(_losAngeles);
      expect(ledger.today, DateTime.utc(2026, 10, 4));
      final kept = ledger.entries.byId('breakfast')!;
      expect(kept.date, DateTime.utc(2026, 10, 5), reason: 'never re-dated');
      expect(entryDetail(ledger, kept), startsWith('預定'));
      expect(ledger.balanceService.balance('bank'), 10000);
      // A new entry is dated the phone's day where it is now.
      expect(
        ComposeForm(ledger, type: EntryType.expense).date,
        DateTime.utc(2026, 10, 4),
      );

      fly(_taipei);
      expect(entryDetail(ledger, kept), isNot(startsWith('預定')));
      expect(ledger.balanceService.balance('bank'), 10000 - 120);
    });

    test('the home screen widget is handed the phone\'s day and what has '
        'been spent by it', () async {
      final file = File('${directory.path}/widget.json');
      final widget = HomeWidget(
        file,
        OverviewSettings()..update(widgetFigures: WidgetFigures.amounts),
        refresh: () async {},
        wait: Duration.zero,
      );
      addTearDown(widget.stop);
      widget.follow(widgetBookOf(ledger));
      Map<String, Object?> handed() =>
          jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

      await widget.update();
      expect((handed()['date'], handed()['figure']), ('2026-10-05', '0'));
      // A saving is followed to the widget's file.
      ledger.entryCommands.add(breakfast(ledger.today));
      await Future<void>.delayed(Duration.zero);
      await widget.update();
      expect((handed()['date'], handed()['figure']), ('2026-10-05', '120'));

      // In Los Angeles it is still the 4th: the breakfast is ahead.
      fly(_losAngeles);
      await Future<void>.delayed(Duration.zero);
      await widget.update();
      expect((handed()['date'], handed()['figure']), ('2026-10-04', '0'));
    });
  });

  group('the lock', () {
    const password = 'correct horse battery';

    test('locked after five minutes away, the ledger opens with its '
        'password, not another, and holds what it held', () async {
      final startup = Startup(
        LedgerVault(
          directory,
          codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
        ),
      );
      addTearDown(() {
        if (startup.state is Ready) startup.lock();
      });
      await startup.setUp(password);
      final clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 4, 4)));
      Future<Ledger> open() => SqlLedgerDataSource(
        (startup.state as Ready).vault.store,
        clock: clock,
      ).load();

      final ledger = await open();
      ledger.accountCommands.addAccount(
        const Account('bank', '銀行', AccountKind.bank, 10000),
      );
      ledger.entryCommands.add(
        Entry(
          id: 'lunch',
          date: DateTime.utc(2026, 10, 4),
          type: EntryType.expense,
          amount: 180,
          account: 'bank',
          category: '其他支出',
          note: '便當',
        ),
      );
      await ledger.settled;

      var running = Duration.zero;
      final gate = LockGate<AppRoute>(
        startup,
        autoLock: () => AutoLock.standard,
        clock: AwayClock(running: () => running),
        onErrand: () => false,
        timer: (after, then) => _NoTimer(),
      );
      addTearDown(gate.dispose);
      gate.left();
      running += const Duration(minutes: 5);
      expect(gate.returned(), isTrue);
      await pumpEventQueue();
      expect(startup.state, isA<Locked>());

      await expectLater(
        startup.unlockWithPassword('wrong horse'),
        throwsA(const KeyringException(KeyringError.wrongSecret)),
      );
      expect(startup.state, isA<Locked>());

      await startup.unlockWithPassword(password);
      expect(startup.state, isA<Ready>());
      final back = await open();
      expect(back.entries.byId('lunch')?.note, '便當');
      expect(back.balanceService.balance('bank'), 10000 - 180);
    });
  });
}

/// A timer that never rings: the test moves the away clock itself.
final class _NoTimer implements Timer {
  @override
  void cancel() {}
  @override
  bool get isActive => false;
  @override
  int get tick => 0;
}
