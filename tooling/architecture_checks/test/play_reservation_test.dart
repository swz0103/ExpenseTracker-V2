import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// SEC-09: what is set aside for Google Play stays off, so the sideloaded
/// app keeps its id, signing and updates; docs/android.md says what
/// turning it on takes.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  String read(String path) => File(p.join(root, path)).readAsStringSync();
  final gradle = read('apps/expense_tracker/android/app/build.gradle.kts');

  test('the sideloaded app keeps its id; only an asked-for property gives '
      'the play flavor a suffix', () {
    expect(
      gradle,
      contains('applicationId = "io.github.swz0103.expensetracker"'),
    );
    expect(
      gradle,
      contains('create("sideload") { dimension = "distribution" }'),
    );
    expect(
      'applicationIdSuffix'.allMatches(gradle.split('create("play")')[0]),
      isEmpty,
      reason: 'no suffix outside the play flavor',
    );
    expect(
      gradle,
      contains('providers.gradleProperty("playApplicationIdSuffix")'),
    );
    expect(
      gradle,
      contains('playApplicationIdSuffix?.let { applicationIdSuffix = it }'),
    );
    // No build asks for it yet.
    for (final workflow in Directory(
      p.join(root, '.github', 'workflows'),
    ).listSync().whereType<File>()) {
      expect(
        workflow.readAsStringSync(),
        isNot(contains('playApplicationIdSuffix')),
        reason: p.basename(workflow.path),
      );
    }
  });

  test('what is run from a computer never has the released app\'s id, which '
      'would uninstall it and its books (D218)', () {
    final types = gradle.split('buildTypes {')[1];
    final beforeRelease = types.split('release {')[0];
    expect(beforeRelease, contains('listOf("debug", "profile")'));
    expect(beforeRelease, contains('applicationIdSuffix = ".dev"'));
    expect(
      'applicationIdSuffix'.allMatches(types),
      hasLength(1),
      reason: 'the release keeps the id people have installed',
    );
  });

  test('signing still reads key.properties only, and the docs say what '
      'Google Play needs', () {
    expect(gradle, isNot(contains('ANDROID_PLAY')));
    final android = read('docs/android.md');
    for (final words in [
      '## 上架 Google Play 前',
      '-PplayApplicationIdSuffix=.play',
      'SCHEDULE_EXACT_ALARM',
      'ANDROID_PLAY_UPLOAD_KEYSTORE_BASE64',
      'shortcuts.xml',
    ]) {
      expect(android, contains(words));
    }
  });
}
