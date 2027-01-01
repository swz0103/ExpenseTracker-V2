import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The Android build's Gradle dependency locking stays in place:
/// the app's release and debug runtime classpaths and the buildscripts are
/// locked, the lockfiles are written by a workflow that runs on the pull
/// requests that can change them (or by hand) and reports drift, and the
/// builds CI runs check them, never rewrite them
/// (android/app/build.gradle.kts says how it works).
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  final android = p.join(root, 'apps', 'expense_tracker', 'android');
  String read(String path) => File(path).readAsStringSync();
  String workflow(String name) =>
      read(p.join(root, '.github', 'workflows', name));

  /// A `buildscript { configurations.classpath { ...locking... } }` block.
  final lockedBuildscript = RegExp(
    r'buildscript\s*\{\s*configurations\.classpath\s*\{\s*'
    r'resolutionStrategy\.activateDependencyLocking\(\)',
  );

  test('the buildscripts lock their classpath', () {
    for (final file in [
      p.join(android, 'settings.gradle.kts'),
      p.join(android, 'build.gradle.kts'),
      p.join(android, 'app', 'build.gradle.kts'),
    ]) {
      expect(
        lockedBuildscript.hasMatch(read(file)),
        isTrue,
        reason: '${p.relative(file, from: root)} no longer locks its classpath',
      );
    }
  });

  test('the app locks its release and debug runtime classpaths', () {
    final app = read(p.join(android, 'app', 'build.gradle.kts'));
    final pattern = RegExp(r'Regex\("(.+?)"\)')
        .firstMatch(app.substring(app.indexOf('val lockedClasspath')));
    expect(pattern, isNotNull, reason: 'the locked classpaths are not named');
    final locked = RegExp(pattern!.group(1)!.replaceAll(r'\\', r'\'));
    for (final name in [
      'sideloadReleaseRuntimeClasspath',
      'playReleaseRuntimeClasspath',
      'sideloadDebugRuntimeClasspath',
      'playDebugRuntimeClasspath',
    ]) {
      expect(locked.hasMatch(name), isTrue, reason: '$name is not locked');
    }
    // The tests' own classpaths are not: they never ship.
    expect(locked.hasMatch('sideloadDebugUnitTestRuntimeClasspath'), isFalse);
    expect(
      app,
      contains(
        'configurations.matching { lockedClasspath.matches(it.name) }'
        '.configureEach {\n'
        '    resolutionStrategy.activateDependencyLocking()',
      ),
    );
    // Only the engine is left out, and only an explicit property turns the
    // check into a warning; nothing else changes the lock mode.
    final ignored = RegExp(r'ignoredDependencies\.add\("([^"]+)"\)')
        .allMatches(app)
        .map((m) => m.group(1))
        .toList();
    expect(ignored, ['io.flutter:*']);
    final modes = RegExp(r'lockMode\.set\((\w+(?:\.\w+)*)\)')
        .allMatches(app)
        .map((m) => m.group(1))
        .toList();
    expect(modes, ['LockMode.LENIENT']);
    expect(
      app,
      contains(
        'if (providers.gradleProperty("lenientDependencyLocks").orNull == '
        '"true") {\n        lockMode.set(LockMode.LENIENT)',
      ),
    );
  });

  test('only the emulator workflows relax the locks; none rewrites them', () {
    for (final f in Directory(
      p.join(root, '.github', 'workflows'),
    ).listSync().whereType<File>()) {
      final name = p.basename(f.path);
      final text = f.readAsStringSync();
      expect(
        text.contains('lenientDependencyLocks'),
        {'emulator.yml', 'android-versions.yml'}.contains(name),
        reason:
            '$name: only the workflows whose debug build carries '
            'integration_test may relax the Gradle locks',
      );
      expect(
        text.contains('--write-locks'),
        name == 'gradle-locks.yml',
        reason: '$name: only gradle-locks.yml writes the Gradle locks',
      );
    }
    // The Kotlin tests and both flavor builds run with the locks checked.
    final build = workflow('android.yml');
    expect(build, contains(':app:testSideloadDebugUnitTest'));
    expect(build, contains('--flavor sideload'));
    expect(build, contains('--flavor play'));
  });

  test('gradle-locks.yml writes, keeps and compares the lockfiles', () {
    final text = workflow('gradle-locks.yml');
    final yaml = loadYaml(text) as YamlMap;
    final on = yaml['on'] as YamlMap;
    expect(on.keys, ['workflow_dispatch', 'pull_request']);
    final paths = ((on['pull_request'] as YamlMap)['paths'] as YamlList)
        .cast<String>();
    expect(
      paths,
      containsAll([
        'apps/expense_tracker/android/**',
        'apps/expense_tracker/pubspec.lock',
        // Every workflow, so a Flutter bump (flutter_pin_test.dart) and a
        // change to this workflow itself are checked too.
        '.github/workflows/*.yml',
      ]),
      reason: 'a change to the Android build is checked against its locks',
    );
    expect((yaml['permissions'] as YamlMap)['contents'], 'read');
    final jobs = yaml['jobs'] as YamlMap;
    expect(jobs.keys, ['locks']);
    final job = jobs['locks'] as YamlMap;
    expect(job['timeout-minutes'], isA<int>());
    expect((job['permissions'] as YamlMap).length, 1);
    final steps = (job['steps'] as YamlList).cast<YamlMap>();
    for (final step in steps) {
      final uses = step['uses'];
      if (uses is! String || uses.startsWith('./')) continue;
      expect(
        uses,
        matches(RegExp(r'^[\w.-]+/[\w./-]+@[0-9a-f]{40}$')),
        reason: '$uses is not pinned to a commit',
      );
      if (uses.startsWith('actions/checkout@')) {
        expect((step['with'] as YamlMap)['persist-credentials'], isFalse);
      }
    }
    final runs = [for (final s in steps) '${s['run'] ?? ''}'].join('\n');
    expect(runs, contains('--write-locks :app:dependencies'));
    YamlMap uploaded(String name) => steps.firstWhere(
      (s) =>
          '${s['uses']}'.startsWith('actions/upload-artifact@') &&
          (s['with'] as YamlMap)['name'] == name,
    );
    final upload = uploaded('gradle-lockfiles');
    final w = upload['with'] as YamlMap;
    expect(w['path'], 'apps/expense_tracker/android/**/*.lockfile');
    expect(w['if-no-files-found'], 'error');
    // The license page's notices are read again for the
    // locks written, and kept beside them.
    final write = steps.indexWhere(
      (s) => '${s['run'] ?? ''}'.contains('--write-locks'),
    );
    final notices = steps.indexWhere(
      (s) => '${s['run'] ?? ''}'.contains('tool/google_notices.py'),
    );
    expect(notices, greaterThan(write));
    expect('${steps[notices]['run']}', contains('tool/notice_files.py'));
    final kept = uploaded('license-notices');
    expect(steps.indexOf(kept), greaterThan(notices));
    expect(
      '${(kept['with'] as YamlMap)['path']}',
      allOf(contains('google-third-party.json'), contains('notice-files.json')),
    );
    // The comparison comes after the upload, so drift still leaves the
    // new lockfiles to download, and it fails the run.
    final compare = steps.indexWhere(
      (s) => '${s['run'] ?? ''}'.contains('--untracked-files=all'),
    );
    expect(compare, greaterThan(steps.indexOf(upload)));
    expect('${steps[compare]['run']}', contains('exit 1'));
    // The notices ask the network and can fail; the
    // locks are kept before them and compared even when they failed.
    expect(steps.indexOf(upload), greaterThan(write));
    expect(steps.indexOf(upload), lessThan(notices));
    expect(upload['if'], isNull);
    expect(steps[write]['id'], 'write');
    expect(
      steps[compare]['if'],
      r"${{ !cancelled() && steps.write.outcome == 'success' }}",
    );
    for (final step in steps.take(compare)) {
      expect(
        step['continue-on-error'],
        isNull,
        reason: 'a failing notice step still fails the run',
      );
    }
  });

  test('the lockfiles are scanned and Dependabot covers Gradle', () {
    final scan = loadYaml(workflow('supply-chain.yml')) as YamlMap;
    final paths =
        ((scan['on'] as YamlMap)['pull_request'] as YamlMap)['paths']
            as YamlList;
    expect(paths, contains('apps/expense_tracker/android/**/*.lockfile'));
    final dependabot =
        loadYaml(read(p.join(root, '.github', 'dependabot.yml'))) as YamlMap;
    final gradle = (dependabot['updates'] as YamlList)
        .cast<YamlMap>()
        .where((u) => u['package-ecosystem'] == 'gradle')
        .toList();
    expect(gradle, hasLength(1));
    expect(gradle.single['directory'], '/apps/expense_tracker/android');
  });

  group('the vulnerability scan reads every Gradle lockfile', () {
    // osv-scanner goes by the file's name and passes over any other, saying
    // nothing.
    const known = {'gradle.lockfile', 'buildscript-gradle.lockfile'};
    final committed = [
      for (final file in Directory(android).listSync(recursive: true))
        if (file is File && file.path.endsWith('.lockfile'))
          p.relative(file.path, from: root).replaceAll(r'\', '/'),
    ];
    late Directory copies;

    setUp(() => copies = Directory.systemTemp.createTempSync('osv-copies'));
    tearDown(() => copies.deleteSync(recursive: true));

    test('one under a name it does not know is copied under one it does', () {
      final result = Process.runSync('bash', [
        'tooling/ci/osv_lockfile_copies.sh',
        copies.path,
      ], workingDirectory: root);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final others = committed.where((f) => !known.contains(p.basename(f)));
      expect(others, contains(endsWith('/settings-gradle.lockfile')));
      for (final file in others) {
        final folder = p.join(copies.path, p.withoutExtension(file));
        expect(
          File(p.join(folder, 'gradle.lockfile')).readAsStringSync(),
          read(p.join(root, file)),
          reason: file,
        );
        // What is accepted for the build's plugins goes with the copy.
        expect(
          File(p.join(folder, 'osv-scanner.toml')).readAsStringSync(),
          read(p.join(root, 'tooling', 'ci', 'osv-build-plugins.toml')),
        );
      }
    }, skip: Platform.isWindows ? 'the script runs in bash' : null);

    test('the scan runs after the copies are made, over them too', () {
      final scan = loadYaml(workflow('supply-chain.yml')) as YamlMap;
      final steps =
          (((scan['jobs'] as YamlMap)['osv'] as YamlMap)['steps'] as YamlList)
              .cast<YamlMap>();
      final copy = steps.indexWhere(
        (s) => s['run'] == 'bash tooling/ci/osv_lockfile_copies.sh osv-copies',
      );
      final scanner = steps.indexWhere(
        (s) => '${s['uses']}'.startsWith('google/osv-scanner-action/'),
      );
      expect(copy, isNonNegative);
      expect(scanner, greaterThan(copy));
      final arguments = (steps[scanner]['with'] as YamlMap)['scan-args'];
      expect('$arguments'.trim().split('\n'), contains('--recursive'));
      expect('$arguments'.trim().split('\n').last, './');
    });

    test('a weakness is accepted for the build\'s plugins alone, with why and '
        'until when', () {
      // A file of this name would be read for what the app ships.
      final everywhere = [
        for (final folder in ['.', 'apps', 'infrastructure', 'modules'])
          for (final file in Directory(
            p.join(root, folder),
          ).listSync(recursive: folder != '.'))
            if (p.basename(file.path) == 'osv-scanner.toml') file.path,
      ];
      expect(everywhere, isEmpty);
      final accepted = read(
        p.join(root, 'tooling', 'ci', 'osv-build-plugins.toml'),
      ).split('[[IgnoredVulns]]').skip(1);
      expect(accepted, isNotEmpty);
      for (final entry in accepted) {
        expect(
          entry,
          matches(RegExp(r'^id = "GHSA-[\w-]+"$', multiLine: true)),
        );
        expect(
          entry,
          matches(
            RegExp(r'^effectiveUntil = \d{4}-\d\d-\d\d$', multiLine: true),
          ),
        );
        expect(entry, matches(RegExp(r'^reason = ".{20,}"$', multiLine: true)));
      }
    });
  });

  test('a committed app lockfile locks every locked classpath', () {
    final lockfile = File(p.join(android, 'app', 'gradle.lockfile'));
    if (!lockfile.existsSync()) {
      markTestSkipped(
        'no Gradle lockfile is committed yet '
        '(written by gradle-locks.yml)',
      );
      return;
    }
    final configurations = <String>{};
    for (final line in lockfile.readAsLinesSync()) {
      if (line.startsWith('#') || !line.contains('=')) continue;
      final value = line.substring(line.indexOf('=') + 1);
      configurations.addAll(value.split(',').where((c) => c.isNotEmpty));
      expect(
        line,
        isNot(startsWith('io.flutter:')),
        reason: 'the engine is left out of the locks',
      );
    }
    expect(
      configurations,
      containsAll([
        'sideloadReleaseRuntimeClasspath',
        'playReleaseRuntimeClasspath',
        'sideloadDebugRuntimeClasspath',
        'playDebugRuntimeClasspath',
      ]),
    );
  });
}
