import 'dart:io';

import 'package:expense_tracker/src/core/platform/background_plan.dart';
import 'package:expense_tracker/src/features/backup/model/backup_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/ledger_backup.dart' show BackupHeader;

/// The backups' rules have one owner, and the background job
/// (BackupWorker.kt) follows the ones it is handed.
void main() {
  const kotlin = 'android/app/src/main/kotlin/io/github/swz0103/expensetracker';

  test('7 days, 4 weeks and 6 months stay; the phone daily or '
      'weekly, Drive daily, the app weekly', () {
    expect(BackupRules.keepDays, 7);
    expect(BackupRules.keepWeeks, 4);
    expect(BackupRules.keepMonths, 6);
    expect(BackupRules.phoneEvery(daily: true), const Duration(days: 1));
    expect(BackupRules.phoneEvery(daily: false), const Duration(days: 7));
    expect(BackupRules.drive, const Duration(days: 1));
    expect(BackupRules.own, const Duration(days: 7));
    expect(BackupRules.driveFolder, '記帳本備份');
  });

  test('a ledger\'s backups in the phone\'s folder are named by its mark '
      'and the time, so they sort by time', () {
    expect(BackupRules.markOf('ledger-one'), 'ledger');
    expect(BackupRules.markOf('a1-b2'), 'a1b2');
    expect(
      BackupRules.phoneName('abc123', DateTime(2026, 10, 28, 11, 4)),
      '記帳本-abc123-20261028-1104.etbk',
    );
    expect(BackupRules.phonePrefix('abc123'), '記帳本-abc123-');
  });

  test('the job is handed every rule, in the fields it reads', () {
    final handed = BackupRules.handover(
      'abc123',
      DateTime(2026, 10, 28, 11, 4),
      readable: [...BackupHeader.readable]..sort(),
    );
    expect(handed, {
      'keepDays': 7,
      'keepWeeks': 4,
      'keepMonths': 6,
      'daily': 86400000, // 24 × 60 × 60 × 1000
      'weekly': 604800000, // 7 × 86,400,000
      'drive': 86400000,
      'phoneName': '記帳本-abc123-20261028-1104.etbk',
      'phonePrefix': '記帳本-abc123-',
      'suffix': '.etbk',
      'driveFolder': '記帳本備份',
      // The versions the app reads: a copy it wrote reads back
      // in the job as here, whatever versions come.
      'readable': [...BackupHeader.readable]..sort(),
    });
    // BackupWorker.kt reads each into BackupPlan.Handed, and reads no other
    // but the count a v2 ready.json handed.
    final worker = File('$kotlin/BackupWorker.kt').readAsStringSync();
    final start = worker.indexOf('private fun handed(');
    final body = worker.substring(
      start,
      worker.indexOf(
        '\n            )',
        worker.indexOf('BackupPlan.Handed(', start),
      ),
    );
    final read = {
      for (final m in RegExp(
        r'(?:it\.get\w+|whole)\("(\w+)"\)',
      ).allMatches(body))
        m[1]!,
    };
    expect(read, {...handed.keys, 'keep'});
    final plan = File('$kotlin/BackupPlan.kt').readAsStringSync();
    for (final field in handed.keys) {
      expect(plan, contains('val $field: '), reason: field);
    }
  });

  test('the jobs read the settings the app hands them '
      '(background.json), not the settings file, and each key they read is '
      'one handed over', () {
    final handed = BackgroundPlan.plan(
      updateChecks: true,
      updateSkipped: 412,
      updateLaterUntil: DateTime.utc(2026, 10, 29),
      updateOpens: true,
      drive: (
        photos: false,
        photosOnWifi: true,
        since: DateTime.utc(2026, 10, 28),
        at: DateTime.utc(2026, 10, 28),
        revision: 1,
      ),
      phone: (
        folder: 'sealed',
        id: 'f1',
        daily: false,
        at: DateTime.utc(2026, 10, 28),
        revision: 1,
      ),
    );
    final drive = handed['drive']! as Map<String, Object?>;
    final phone = handed['phone']! as Map<String, Object?>;
    expect(handed.keys, [
      'v',
      'updateChecks',
      'updateSkipped',
      'updateLaterUntil',
      'updateOpens',
      'drive',
      'phone',
    ]);
    // 2026-10-29T00:00:00Z.
    expect(
      (handed['updateSkipped'], handed['updateLaterUntil']),
      (412, 1793232000000),
    );
    expect(drive.keys, ['photos', 'photosOnWifi', 'since', 'at', 'revision']);
    expect(phone.keys, ['folder', 'id', 'daily', 'at', 'revision']);
    // 2026-10-28T00:00:00Z is 1,793,145,600,000 ms after 1970: the job
    // reads milliseconds, and parses no date.
    expect((drive['at'], drive['since']), (1793145600000, 1793145600000));

    final worker = File('$kotlin/BackupWorker.kt').readAsStringSync();
    expect(worker, isNot(contains('PREFERENCES')));
    for (final read in [
      'AppFiles.BACKGROUND',
      'optJSONObject("phone")',
      'optJSONObject("drive")',
      'phone.getString("id")',
      'phone.getString("folder")',
      'phone.optBoolean("daily")',
      'drive.optBoolean("photos", ',
      'drive.optBoolean("photosOnWifi", true)',
      'drive.optLong("since")',
      'handed.isNull("at")',
      'handed.optLong("at")',
      'handed.isNull("revision")',
      'handed.optInt("revision")',
      '.isNull("drive")',
    ]) {
      expect(worker, contains(read), reason: read);
    }
    final update = File(
      'android/app/src/sideload/kotlin/io/github/swz0103/expensetracker/'
      'UpdateWorker.kt',
    ).readAsStringSync();
    expect(update, contains('AppFiles.BACKGROUND'));
    expect(update, contains('optBoolean("updateChecks", true)'));
    expect(update, contains('optInt("updateSkipped", 0)'));
    expect(update, contains('optLong("updateLaterUntil", 0L)'));
    expect(handed['updateOpens'], isTrue);
    expect(
      File(
        'android/app/src/sideload/kotlin/io/github/swz0103/expensetracker/'
        'AfterUpdate.kt',
      ).readAsStringSync(),
      allOf(
        contains('AppFiles.BACKGROUND'),
        contains('handed.isNull("updateOpens")'),
        contains('handed.getBoolean("updateOpens")'),
      ),
    );
    // The folder opens with what the app sealed it for.
    expect(
      File('$kotlin/QuickSeal.kt').readAsStringSync(),
      contains('const val FOLDER_CONTEXT = "${BackgroundPlan.folderContext}"'),
    );
  });

  group('a backup is late for the rhythm chosen', () {
    final last = DateTime(2026, 11, 1, 21);
    DateTime after(int days) => last.add(Duration(days: days));

    test('weekly to the phone folder alone: never late on days 4 to 9', () {
      final every = BackupRules.rhythm(
        drive: false,
        phone: true,
        phoneDaily: false,
      )!;
      expect(every, BackupRules.weekly);
      for (var day = 4; day <= 9; day++) {
        expect(BackupRules.stale(last, after(day), every: every), isFalse);
      }
      // 7 days and the 2-day grace gone by: day 10.
      expect(BackupRules.stale(last, after(10), every: every), isTrue);
    });

    test('daily, or with Drive linked: late after three days', () {
      for (final every in [
        BackupRules.rhythm(drive: false, phone: true, phoneDaily: true)!,
        BackupRules.rhythm(drive: true, phone: true, phoneDaily: false)!,
        BackupRules.rhythm(drive: true, phone: false, phoneDaily: false)!,
      ]) {
        expect(every, BackupRules.daily);
        expect(BackupRules.stale(last, after(3), every: every), isFalse);
        expect(BackupRules.stale(last, after(4), every: every), isTrue);
      }
    });

    test('one noted after now, by a clock set wrong, is late', () {
      final now = DateTime(2026, 10, 28);
      final ahead = DateTime(2027, 10, 28);
      expect(BackupRules.stale(ahead, now, every: BackupRules.weekly), isTrue);
      expect(
        BackupRules.stale(
          now,
          now.add(const Duration(minutes: 1)),
          every: BackupRules.daily,
        ),
        isFalse,
      );
    });

    test('no rhythm with no automatic backup', () {
      expect(
        BackupRules.rhythm(drive: false, phone: false, phoneDaily: true),
        isNull,
      );
    });
  });

  test('a backup is due with none yet, after its rhythm once the '
      'ledger changed, and at once when the last was noted after now', () {
    final now = DateTime(2026, 10, 28, 9);
    const every = BackupRules.daily;
    expect(BackupRules.due(null, now, every: every, changed: false), isTrue);
    final yesterday = now.subtract(every);
    expect(
      BackupRules.due(yesterday, now, every: every, changed: true),
      isTrue,
    );
    expect(
      BackupRules.due(yesterday, now, every: every, changed: false),
      isFalse,
    );
    expect(
      BackupRules.due(
        now.subtract(const Duration(hours: 23)),
        now,
        every: every,
        changed: true,
      ),
      isFalse,
    );
    // Noted while the clock was a year on, then put right: waiting for
    // 2027 would stop every backup for a year.
    final ahead = DateTime(2027, 10, 28);
    expect(BackupRules.due(ahead, now, every: every, changed: false), isTrue);
    expect(BackupRules.due(ahead, now, every: every, changed: true), isTrue);
  });
}
