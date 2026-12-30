// What runs when the app leaves the screen: a regression test.
import 'dart:io';

import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/outbox.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hidden then paused in one tick make one backup, not two', () async {
    final directory = Directory.systemTemp.createTempSync('p3-4-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final preferences = BackupSettings()
      ..phoneFolderSet('content://tree/backups', name: 'x');
    var written = 0;
    final box = Outbox(
      directory,
      preferences,
      write: (places) async {
        final folder = places.single.folder..createSync(recursive: true);
        written++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final file = File('${folder.path}/b-$written.etbk')
          ..writeAsStringSync('x');
        return [(file: file, photos: const [])];
      },
      revision: () => 1,
      ledger: 'l',
      readable: const [3, 4, 5],
      schedule: ({required on}) =>
          Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    // The app calls prepare() for hidden and again for paused.
    await Future.wait([box.prepare(), box.prepare()]);
    expect(written, 1);
  });
}
