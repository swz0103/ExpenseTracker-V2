import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// What is set aside for Google Play stays off, so the sideloaded
/// app keeps its id, signing and updates; docs/release.md says what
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
      'would uninstall it and its books', () {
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
    final release = read('docs/release.md');
    for (final words in [
      '## 上架 Google Play 前',
      '-PplayApplicationIdSuffix=.play',
      'SCHEDULE_EXACT_ALARM',
      'ANDROID_PLAY_UPLOAD_KEYSTORE_BASE64',
      'shortcuts.xml',
    ]) {
      expect(release, contains(words));
    }
  });

  /// The permissions [flavor]'s own manifest asks for; none without one.
  Set<String> asked(String flavor) {
    final manifest = File(
      p.join(
        root,
        'apps/expense_tracker/android/app/src',
        flavor,
        'AndroidManifest.xml',
      ),
    );
    if (!manifest.existsSync()) return const {};
    return {
      for (final m in RegExp(
        r'<uses-permission[^>]*android:name="([^"]+)"',
      ).allMatches(manifest.readAsStringSync()))
        m[1]!,
    };
  }

  test('installing updates and opening after one are the sideloaded app\'s '
      'alone: the play flavor asks for neither', () {
    const own = {
      'android.permission.REQUEST_INSTALL_PACKAGES',
      'android.permission.SYSTEM_ALERT_WINDOW',
    };
    expect(asked('sideload'), own);
    expect(asked('main'), isNotEmpty);
    expect(asked('main').intersection(own), isEmpty);
    expect(asked('play'), isEmpty);
    // A library could still bring one: the bundle itself is read as well.
    final workflow = read('.github/workflows/android.yml');
    for (final permission in own) {
      expect(
        workflow,
        contains(
          "if grep -aq '${permission.split('.').last}' "
          r'"$manifest"; then',
        ),
      );
    }
  });

  test('being allowed over other apps serves only to open this one after an '
      'update: nothing is ever drawn over another', () {
    final sources =
        Directory(p.join(root, 'apps/expense_tracker/android/app/src'))
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.kt') || f.path.endsWith('.java'));
    // Every kind of window that lies over others, and what adds one.
    final drawn = RegExp(
      r'TYPE_(APPLICATION_OVERLAY|ACCESSIBILITY_OVERLAY|SYSTEM_\w+|PHONE|'
      r'PRIORITY_PHONE|TOAST)\b|WINDOW_SERVICE|WindowManager::class|'
      r'\bwindowManager\b',
    );
    final users = <String>{};
    for (final file in sources) {
      final text = file.readAsStringSync();
      expect(
        drawn.allMatches(text).map((m) => m[0]),
        isEmpty,
        reason: file.path,
      );
      if (text.contains('canDrawOverlays') ||
          text.contains('MANAGE_OVERLAY_PERMISSION')) {
        users.add(p.basename(file.path));
      }
    }
    expect(users, {'AfterUpdate.kt'});
  });
}
