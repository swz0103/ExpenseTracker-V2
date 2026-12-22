import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app and its Android side talk over one channel by method name
/// (lib/src/app/android/channel.dart, MainActivity.kt and its parts). A
/// name typed differently on one side fails only on a phone, so each name
/// the app calls must be one the Android side answers, and each the
/// Android side sends must be one the app listens for.
void main() {
  String all(String folder, String suffix) => [
    for (final entity in Directory(folder).listSync(recursive: true))
      if (entity is File && entity.path.endsWith(suffix))
        entity.readAsStringSync(),
  ].join('\n');

  Set<String> found(String text, List<String> patterns) => {
    for (final pattern in patterns)
      for (final match in RegExp(pattern).allMatches(text)) match[1]!,
  };

  final dart = all('lib', '.dart');
  // The shared code and the sideload flavor's (the update installer; the
  // play flavor answers nothing more).
  final kotlin = [
    all('android/app/src/main/kotlin', '.kt'),
    all('android/app/src/sideload/kotlin', '.kt'),
  ].join('\n');

  test('every method the app calls is answered on Android', () {
    final called = found(dart, [
      r"invoke(?:List|Map)?Method(?:<[^(]*?>)?\(\s*'(\w+)'",
      // keystore.dart's own wrapper around the channel.
      r"_call\(\s*'(\w+)'",
    ]);
    final answered = found(kotlin, [
      r'"(\w+)"\s*->',
      r'call\.method\s*[!=]=\s*"(\w+)"',
    ]);
    expect(called, isNotEmpty);
    expect(called.difference(answered), isEmpty);
  });

  test('every method Android sends is listened for in the app', () {
    final sent = found(kotlin, [r'invokeMethod\(\s*"(\w+)"']);
    final heard = found(dart, [r"call\.method\s*==\s*'(\w+)'"]);
    expect(sent, isNotEmpty);
    expect(sent.difference(heard), isEmpty);
  });

  // Review 56 finding 6: the keys of each call's arguments and results,
  // which fail as silently as a method name when typed differently.
  final adapters = all('lib/src/app/android', '.dart');
  Set<String> quoted(String text) => found(text, [r"'(\w+)'"]);

  test('every argument Android reads is one the app sends', () {
    final read = found(kotlin, [r'argument<[^(]*>\(\s*"(\w+)"\s*\)']);
    final sent = found(adapters, [r"'(\w+)'\s*:"]);
    expect(read, isNotEmpty);
    expect(read.difference(sent), isEmpty);
  });

  test('every result key Android returns is one the app reads', () {
    final returned = found(kotlin, [r'"(\w+)"\s+to\s']);
    expect(returned, isNotEmpty);
    expect(returned.difference(quoted(adapters)), isEmpty);
  });

  test("an alert's fields are those Android keeps", () {
    final reminders = File(
      'android/app/src/main/kotlin/io/github/swz0103/expensetracker/Reminders.kt',
    ).readAsStringSync();
    Set<String> listed(String name) => found(
      RegExp('val $name = listOf\\(([^)]*)\\)').firstMatch(reminders)![1]!,
      [r'"(\w+)"'],
    );
    final kept = {
      ...listed('CLOCK_FIELDS'),
      ...listed('TEXT_FIELDS'),
      // Read on their own (Reminders.replace).
      'at',
      'grace',
      'quiet',
      'actions',
    };
    final adapter = File('lib/src/app/android/notification_adapter.dart')
        .readAsStringSync();
    final body = RegExp(r'alertFields\(Alert alert\) \{([\s\S]*?)\n  \}')
        .firstMatch(adapter)![1]!;
    final written = found(body, [r"'(\w+)'\s*:"]);
    expect(kept, hasLength(15));
    expect(written, kept);
  });
}
