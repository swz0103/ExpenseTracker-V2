import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/outbox.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart'
    show BackupFacts;
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/ledger_backup.dart' show BackupHeader;

/// The versions the app reads, as the app layer hands them over.
final _readable = [...BackupHeader.readable]..sort();

void main() {
  late Directory directory;
  late BackupSettings preferences;
  late List<bool> scheduled;
  var revision = 1;
  var written = 0;
  var reads = 0;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('outbox-');
    preferences = BackupSettings();
    scheduled = [];
    revision = 1;
    written = 0;
    reads = 0;
  });
  tearDown(() => directory.deleteSync(recursive: true));

  /// The phone's clock as the outbox reads it.
  var now = DateTime.utc(2026, 10, 28, 9);
  setUp(() => now = DateTime.utc(2026, 10, 28, 9));

  Outbox outbox({String ledger = 'ledger-one', List<int>? readable}) => Outbox(
    directory,
    preferences,
    write: (places) async {
      reads++;
      return [
        for (final (:folder, :withPhotos) in places)
          (File('${folder.path}/記帳本-${++written}.etbk')
              ..parent.createSync(recursive: true))
            ..writeAsStringSync(
              'backup $revision${withPhotos ? ' with photos' : ''}',
            ),
      ];
    },
    revision: () => revision,
    ledger: ledger,
    readable: readable ?? _readable,
    schedule: ({required on}) async => scheduled.add(on),
    clock: () => now,
  );

  Directory folder() => Outbox.folderOf(directory);
  Map<String, Object?> ready() =>
      jsonDecode(File('${folder().path}/ready.json').readAsStringSync())
          as Map<String, Object?>;
  List<String> backups() => [
    for (final f in folder().listSync())
      if (f.path.endsWith('.etbk')) f.uri.pathSegments.last,
  ];
  void deliver(Map<String, Object?> json) => (File(
    '${folder().path}/delivered.json',
  )..parent.createSync(recursive: true)).writeAsStringSync(jsonEncode(json));

  test('R145-3: no version handed over is a mistake of the app, caught '
      'where it is made', () {
    expect(() => outbox(readable: const []), throwsA(isA<AssertionError>()));
  });

  test('nothing is left, and the job stops, with nowhere to deliver', () async {
    expect(await outbox().prepare(), isFalse);
    expect(scheduled, [false]);
    expect(folder().existsSync(), isFalse);
  });

  test('a changed ledger is left once, the one before replaced', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    expect(scheduled, [true]);
    expect(ready(), {
      'v': 5,
      'file': '記帳本-1.etbk',
      'drivePhotos': false,
      'revision': 1,
      'ledger': 'ledger-one',
      'mark': 'ledger',
      'at': DateTime.utc(2026, 10, 28, 9).millisecondsSinceEpoch,
      // The rules the job follows; it keeps none of its own (review 32).
      'plan': {
        'keepDays': 7,
        'keepWeeks': 4,
        'keepMonths': 6,
        'daily': 86400000, // 24 × 60 × 60 × 1000
        'weekly': 604800000, // 7 × 86,400,000
        'drive': 86400000,
        'phoneName': '記帳本-ledger-20261028-0900.etbk',
        'phonePrefix': '記帳本-ledger-',
        'suffix': '.etbk',
        'driveFolder': '記帳本備份',
        'readable': [3, 4, 5],
      },
    });
    // Unchanged: not written again.
    expect(await box.prepare(), isFalse);
    revision = 2;
    expect(await box.prepare(), isTrue);
    expect(backups(), ['記帳本-2.etbk']);
    expect(ready()['revision'], 2);
  });

  test('a backup left by a version that handed over no rules is handed '
      'them, and not written again', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    final old = ready()
      ..['v'] = 1
      ..remove('plan');
    File('${folder().path}/ready.json').writeAsStringSync(jsonEncode(old));
    expect(await box.prepare(), isFalse);
    expect(written, 1);
    expect(ready()['v'], 5);
    expect((ready()['plan']! as Map<String, Object?>)['keepDays'], 7);
    // R138-2: the versions the job reads are handed over too.
    expect((ready()['plan']! as Map<String, Object?>)['readable'], [3, 4, 5]);
    expect(ready()['file'], '記帳本-1.etbk');
  });

  test('review 119: a change kept while the backup is written is handed '
      'over as the revision the backup holds', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final BackupFacts facts = (
      start: 64,
      extent: (first) => first.length,
      markIn: (leading) => (
        revision: int.parse(
          RegExp(r'^backup (\d+)').firstMatch(utf8.decode(leading))![1]!,
        ),
        lineage: 'k3',
      ),
    );
    final box = Outbox(
      directory,
      preferences,
      write: (places) async {
        final folder = places.single.folder..createSync(recursive: true);
        // An edit kept between asking the revision and writing.
        revision++;
        return [
          File('${folder.path}/記帳本-$revision.etbk')
            ..writeAsStringSync('backup $revision'),
        ];
      },
      revision: () => revision,
      ledger: 'ledger-one',
      readable: _readable,
      facts: facts,
      clock: () => now,
    );
    expect(await box.prepare(), isTrue);
    expect(ready()['revision'], 2);
    // WP4-B3: and its lineage, for the job to mark it with on Drive.
    expect(ready()['lineage'], 'k3');
  });

  test('a revision every place already holds is not left', () async {
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..phoneBackup(DateTime.utc(2026, 10, 27), 1)
      ..update(driveLinked: true)
      ..driveBackup(DateTime.utc(2026, 10, 27), 1);
    expect(await outbox().prepare(), isFalse);
    preferences.driveBackup(DateTime.utc(2026, 10, 27), 0);
    expect(await outbox().prepare(), isTrue);
  });

  test('what the job delivered is noted, for this ledger and folder', () async {
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..update(driveLinked: true);
    final box = outbox();
    await box.prepare();
    final at = DateTime.utc(2026, 10, 28, 15);
    deliver({
      'phone': {
        'at': at.millisecondsSinceEpoch,
        'revision': 1,
        'ledger': 'ledger-one',
        'uri': 'content://tree/backups',
      },
      'drive': {
        'at': at.millisecondsSinceEpoch,
        'revision': 1,
        'ledger': 'ledger-one',
      },
      'problems': <String, Object?>{},
    });
    now = DateTime.utc(2026, 10, 29);
    expect(box.collect(), isEmpty);
    expect(preferences.phoneBackedUp, at);
    expect(preferences.phoneRevision, 1);
    expect(preferences.driveBackedUp, at);
    expect(preferences.driveRevision, 1);
  });

  test('COR-02: a delivery the job noted while the clock was set a year on '
      'is not taken once it is put right: it would hold the next backups '
      'for that year', () async {
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..update(driveLinked: true)
      ..phoneBackup(DateTime.utc(2026, 10, 27), 1)
      ..driveBackup(DateTime.utc(2026, 10, 27), 1);
    final box = outbox();
    final ahead = DateTime.utc(2027, 10, 28).millisecondsSinceEpoch;
    deliver({
      'phone': {
        'at': ahead,
        'revision': 2,
        'ledger': 'ledger-one',
        'uri': 'content://tree/backups',
      },
      'drive': {'at': ahead, 'revision': 2, 'ledger': 'ledger-one'},
    });
    box.collect();
    expect(preferences.phoneBackedUp, DateTime.utc(2026, 10, 27));
    expect(preferences.driveBackedUp, DateTime.utc(2026, 10, 27));
    expect(preferences.phoneRevision, 1);
  });

  test('the revision delivered, as a restore reads it: the highest of the '
      'preferences, the job\'s notes and the backup waiting (review 28)', () {
    expect(Outbox.deliveredRevision(directory, preferences), 0);
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..phoneBackup(DateTime.utc(2026, 10, 28), 40)
      ..driveBackup(DateTime.utc(2026, 10, 28), 41);
    expect(Outbox.deliveredRevision(directory, preferences), 41);
    // The job delivered 57 while the app was closed, not read back yet.
    deliver({
      'phone': {'at': 1, 'revision': 57, 'ledger': 'ledger-one', 'uri': 'x'},
      'drive': {'at': 1, 'revision': 50, 'ledger': 'ledger-one'},
    });
    expect(Outbox.deliveredRevision(directory, preferences), 57);
    // A backup at 60 waits for the job.
    File(
      '${folder().path}/ready.json',
    ).writeAsStringSync(jsonEncode({'revision': 60, 'ledger': 'ledger-one'}));
    expect(Outbox.deliveredRevision(directory, preferences), 60);
  });

  test('another ledger\'s or folder\'s delivery is not this one\'s', () async {
    preferences.phoneFolderSet('content://tree/other', name: '別的');
    final box = outbox();
    final at = DateTime.utc(2026, 10, 28, 15).millisecondsSinceEpoch;
    deliver({
      'phone': {
        'at': at,
        'revision': 1,
        'ledger': 'ledger-one',
        'uri': 'content://tree/backups',
      },
    });
    box.collect();
    expect(preferences.phoneBackedUp, isNull);
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    expect(outbox(ledger: 'ledger-two').collect(), isEmpty);
    expect(preferences.phoneBackedUp, isNull);
  });

  test('a problem in the background is said once', () async {
    final box = outbox();
    folder().createSync(recursive: true);
    deliver({
      'problems': {
        'drive': {'at': 5, 'message': 'offline'},
      },
    });
    expect(box.collect().map((p) => '$p'), ['DeliveryFailed(drive offline)']);
    expect(box.collect(), isEmpty);
    deliver({
      'problems': {
        'drive': {'at': 6, 'message': 'offline'},
      },
    });
    expect(box.collect().map((p) => '$p'), ['DeliveryFailed(drive offline)']);
  });

  test('R34: a problem in the background is kept with its place, and its '
      'code as the job handed it, never words', () async {
    final box = outbox();
    folder().createSync(recursive: true);
    deliver({
      'problems': {
        'phone': {'at': 5, 'message': 'FolderDenied'},
        'drive': {'at': 5, 'message': 'Refused HTTP 403'},
        'elsewhere': {'at': 5, 'message': 'IOException'},
      },
    });
    final [phone, drive] = box.collect();
    expect((phone.step, phone.code), ('背景備份 手機資料夾', 'FolderDenied'));
    expect((drive.step, drive.code), ('背景備份 雲端硬碟', 'Refused HTTP 403'));
    expect(
      ErrorLog.describe(phone),
      'DeliveryFailed: DeliveryFailed(phone FolderDenied)',
    );
    expect(
      ErrorLog.describe(drive),
      'DeliveryFailed: DeliveryFailed(drive Refused HTTP 403)',
    );
    // Words where a code belongs (an older job's) are not kept.
    deliver({
      'problems': {
        'phone': {'at': 6, 'message': '沒有這個資料夾的存取權，請重新選擇'},
        'drive': {'at': 6, 'message': 'alice@example.com'},
      },
    });
    expect([for (final p in box.collect()) p.code], ['Unknown', 'Unknown']);
  });

  test('Drive gets its own copy without the photos when the folder takes '
      'them; with the photos asked for, one copy serves both', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    preferences.update(driveLinked: true);
    expect(await outbox().prepare(), isTrue);
    var json = ready();
    final drive = File('${folder().path}/${json['driveFile']}');
    final phone = File('${folder().path}/${json['file']}');
    expect(drive.readAsStringSync(), 'backup 1');
    expect(phone.readAsStringSync(), 'backup 1 with photos');
    expect(json['drivePhotos'], isFalse);
    expect(backups(), hasLength(2));
    // Both from one read of the book (review 144 R144-2).
    expect(reads, 1);

    revision = 2;
    preferences.update(drivePhotos: true);
    expect(await outbox().prepare(), isTrue);
    json = ready();
    expect(json.containsKey('driveFile'), isFalse);
    expect(json['drivePhotos'], isTrue);
    expect(backups(), hasLength(1), reason: 'the copies before are gone');
  });

  test('Drive alone takes the ledger without the photos', () async {
    preferences.update(driveLinked: true);
    expect(await outbox().prepare(), isTrue);
    final json = ready();
    expect(json.containsKey('driveFile'), isFalse);
    expect(
      File('${folder().path}/${json['file']}').readAsStringSync(),
      'backup 1',
    );
  });

  test('emptied after a reset of the keys: the waiting backup and what '
      'says it is ready go, even with nowhere to deliver now; what was '
      'delivered is kept (review 22 finding 2)', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    deliver({'problems': <String, Object?>{}});
    // Delivery turned off since: the backup would otherwise stay for good.
    preferences.phoneFolderSet(null);
    expect(await box.prepare(), isFalse);
    expect(backups(), ['記帳本-1.etbk']);
    await box.empty();
    expect(backups(), isEmpty);
    expect(File('${folder().path}/ready.json').existsSync(), isFalse);
    expect(File('${folder().path}/delivered.json').existsSync(), isTrue);
    // Nothing there at all: nothing to do.
    directory.deleteSync(recursive: true);
    directory.createSync();
    await box.empty();
  });

  test('emptied after a reset, a backup written with the new keys since '
      'stays with what says it is ready; any other goes (review 141 '
      'LOW-5)', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    // A leftover of a write cut short beside it.
    File('${folder().path}/記帳本-old.etbk').writeAsStringSync('old');
    await box.empty(current: (file) async => file.path.endsWith('-1.etbk'));
    expect(backups(), ['記帳本-1.etbk']);
    expect(ready()['file'], '記帳本-1.etbk');
    // Sealed with the keys before: it goes.
    await box.empty(current: (file) async => false);
    expect(backups(), isEmpty);
    expect(File('${folder().path}/ready.json').existsSync(), isFalse);
  });

  test('a backup prepared while the outbox is emptied waits for it: it '
      'stays, with what says it is ready (review 143 LOW-5)', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    revision = 2;
    final reading = Completer<bool>();
    // The header of the waiting one is still being read when the app is
    // left with a change.
    final emptied = box.empty(current: (file) => reading.future);
    final prepared = box.prepare();
    await pumpEventQueue();
    reading.complete(false);
    await emptied;
    expect(await prepared, isTrue);
    expect(backups(), ['記帳本-2.etbk']);
    expect(ready()['file'], '記帳本-2.etbk');
  });
}
