import 'package:expense_tracker/src/app/android/file_adapter.dart';
import 'package:expense_tracker/src/app/android/platform_channel.dart';
import 'package:expense_tracker/src/core/platform/picked_file.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/ledger_backup.dart';

/// The file chooser (`FilesHandler.kt`): each caller asks for its own
/// cap, and a file over it is refused in the caller's terms.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<Object?> asked;
  var tooLarge = false;
  List<Map<String, Object>>? several;

  setUp(() {
    asked = [];
    tooLarge = false;
    several = null;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      expect(call.method, anyOf('pickFile', 'pickFiles'));
      asked.add((call.arguments as Map)['maxBytes']);
      if (tooLarge) throw PlatformException(code: 'too-large');
      return call.method == 'pickFile' ? '/cache/picked' : several;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(platformChannel, null));

  test(
    'a restore asks for the largest backup, an import for far less',
    () async {
      expect(await androidPickBackup(), '/cache/picked');
      expect(await androidPickImportFile(), '/cache/picked');
      expect(asked, [LedgerBackup.maxBackupBytes, importPickMaxBytes]);
      expect(importPickMaxBytes, lessThan(LedgerBackup.maxBackupBytes ~/ 100));
    },
  );

  test('files chosen together each come with their name and their copy, '
      'none when one is over the cap', () async {
    expect(await androidPickFiles(), isNull, reason: 'cancelled');
    several = [
      {'name': '三月.pdf', 'path': '/cache/chosen/0'},
      {'name': '', 'path': '/cache/chosen/1'},
    ];
    expect(await androidPickFiles(), [
      (name: '三月.pdf', path: '/cache/chosen/0'),
      (name: '', path: '/cache/chosen/1'),
    ]);
    expect(asked, [importPickMaxBytes, importPickMaxBytes]);
    tooLarge = true;
    await expectLater(
      androidPickFiles(),
      throwsA(
        isA<PickedFileTooLarge>().having(
          (e) => e.maxBytes,
          'maxBytes',
          importPickMaxBytes,
        ),
      ),
    );
  });

  test('a backup over the cap is a backup too large', () async {
    tooLarge = true;
    await expectLater(
      androidPickBackup(),
      throwsA(
        isA<BackupException>().having(
          (e) => e.problem,
          'problem',
          BackupProblem.tooLarge,
        ),
      ),
    );
  });

  test('a file to import over the cap names the cap', () async {
    tooLarge = true;
    await expectLater(
      androidPickImportFile(),
      throwsA(
        isA<PickedFileTooLarge>().having(
          (e) => e.maxBytes,
          'maxBytes',
          importPickMaxBytes,
        ),
      ),
    );
  });
}
