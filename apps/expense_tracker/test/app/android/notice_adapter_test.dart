import 'dart:io';

import 'package:expense_tracker/src/app/android/notice_adapter.dart';
import 'package:expense_tracker/src/app/android/platform_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

/// The phone's own switch for reading its notices, asked and opened; and
/// what the phone keeps held to what the app reads.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(platformChannel, null));

  test('asks whether it is allowed, and opens where it is', () async {
    final asked = <String>[];
    Object? answer = true;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      asked.add(call.method);
      return answer;
    });
    const port = AndroidNoticePort();
    expect(await port.allowed(), isTrue);
    answer = null;
    expect(await port.allowed(), isFalse);
    await port.openSettings();
    expect(asked, ['noticesAllowed', 'noticesAllowed', 'openNoticeSettings']);
  });

  test('the phone keeps the notices of the banks the app reads, each by '
      'the bank\'s own mark, and no other', () {
    const main = 'android/app/src/main/kotlin/io/github/swz0103/expensetracker';
    final words = {
      for (final m in RegExp(
        r'const val (\w+) = "([^"]*)"',
      ).allMatches(File('$main/NativeWords.kt').readAsStringSync()))
        m[1]!: m[2]!,
    };
    final apps = File('$main/CardNotices.kt')
        .readAsStringSync()
        .split('val APPS = mapOf(')[1]
        .split('\n        )')
        .first;
    expect(
      {
        for (final m in RegExp(
          r'"([\w.]+)" to NativeWords\.(\w+)',
        ).allMatches(apps))
          m[1]!: words[m[2]!],
      },
      {for (final reader in NoticeReader.values) reader.app: reader.mark},
    );
  });
}
