import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// The nightly mutation run (mutation.yml) failed six nights in a
/// row on main and nobody knew. A failed night now opens an issue, or
/// comments on the one still open, and the first night that passes again
/// closes it: the workflow's `alarm` job, which runs
/// `.github/scripts/scheduled-alarm.sh` (here against a fake `gh`). The
/// weekly run on other versions of Android (android-versions.yml) tells
/// the same way.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));
  String read(String path) => File(p.join(root, path)).readAsStringSync();

  /// Each alarm's own words: TITLE, WHAT and HELP.
  final words = <String, Map<String, String>>{};

  for (final file in ['mutation.yml', 'android-versions.yml']) {
    final workflow = loadYaml(read('.github/workflows/$file')) as YamlMap;
    final jobs = workflow['jobs'] as YamlMap;
    final alarm = jobs['alarm'] as YamlMap?;
    for (final step in (alarm?['steps'] as YamlList?) ?? YamlList()) {
      if ((step as YamlMap)['env'] case final YamlMap env) {
        words[file] = {
          for (final name in ['TITLE', 'WHAT', 'HELP']) name: '${env[name]}',
        };
      }
    }

    group(file, () {
      test('has an alarm job after every other, run on every nightly run '
          'whatever they did', () {
        expect(alarm, isNotNull, reason: '$file has no alarm job');
        final others = {...jobs.keys.cast<String>()}..remove('alarm');
        expect({...(alarm!['needs'] as YamlList).cast<String>()}, others);
        final condition = alarm['if'] as String;
        // always(): it runs when the areas failed, which is the point.
        expect(condition, contains('always()'));
        expect(condition, contains("github.event_name == 'schedule'"));
        expect(
          (workflow['on'] as YamlMap).containsKey('schedule'),
          isTrue,
          reason: 'the alarm is for the nightly run',
        );
      });

      test('may write issues and read the run\'s jobs with GITHUB_TOKEN, and '
          'nothing more', () {
        final permissions = alarm!['permissions'] as YamlMap;
        expect(Map<String, String>.from(permissions), {
          'contents': 'read',
          'issues': 'write',
          'actions': 'read',
        });
        // The workflow itself stays read-only.
        expect(Map<String, String>.from(workflow['permissions'] as YamlMap), {
          'contents': 'read',
        });
      });

      test('runs the script with the result of every job it follows', () {
        final steps = [
          for (final s in alarm!['steps'] as YamlList) s as YamlMap,
        ];
        final step = steps.singleWhere(
          (s) => '${s['run']}'.contains('.github/scripts/scheduled-alarm.sh'),
        );
        expect(
          step['run'],
          r'bash .github/scripts/scheduled-alarm.sh "$RESULT"',
        );
        final env = step['env'] as YamlMap;
        expect(env['GH_TOKEN'], r'${{ github.token }}');
        final result = env['RESULT'] as String;
        for (final job in alarm['needs'] as YamlList) {
          expect(result, contains("needs.$job.result == 'success'"));
        }
        expect(result, contains("'passed'"));
        expect(result, contains("'failed'"));
        expect(env['RUN_ID'], r'${{ github.run_id }}');
        expect(env['RUN_URL'], contains(r'${{ github.run_id }}'));
        // Every action pinned to a full commit, as everywhere else.
        for (final s in steps) {
          if (s['uses'] case final String uses) {
            expect(uses, matches(RegExp(r'@[0-9a-f]{40}$')));
          }
        }
      });
    });
  }

  test('each alarm keeps an issue of its own', () {
    final titles = [for (final w in words.values) w['TITLE']];
    expect(titles, hasLength(2));
    expect(titles.toSet(), hasLength(2));
    expect(titles, isNot(contains('null')));
  });

  group('the script, against a fake gh', () {
    late Directory temp;
    late Directory fake;

    void issues(String json) =>
        File(p.join(fake.path, 'issues.json')).writeAsStringSync(json);

    setUp(() {
      temp = Directory.systemTemp.createTempSync('scheduled_alarm');
      fake = Directory(p.join(temp.path, 'fake'))..createSync();
      Directory(p.join(temp.path, 'bin')).createSync();
      final gh = File(p.join(temp.path, 'bin', 'gh'))
        ..writeAsStringSync(_fakeGh);
      Process.runSync('chmod', ['+x', gh.path]);
      issues('[]');
      File(p.join(fake.path, 'jobs.json')).writeAsStringSync('''
{"jobs": [
  {"name": "runner", "conclusion": "success"},
  {"name": "area (budget)", "conclusion": "failure"},
  {"name": "area (core)", "conclusion": "success"},
  {"name": "area (domain)", "conclusion": "cancelled"}
]}''');
    });

    tearDown(() => temp.deleteSync(recursive: true));

    const open = '''[
  {"number": 3, "title": "Something else"},
  {"number": 9, "title": "Nightly mutation score failed",
   "pull_request": {"url": "x"}},
  {"number": 12, "title": "Nightly mutation score failed"},
  {"number": 7, "title": "Nightly mutation score failed"}
]''';

    ProcessResult alarm(String result) {
      final summary = File(p.join(temp.path, 'summary.md'));
      return Process.runSync(
        'bash',
        [p.join(root, '.github', 'scripts', 'scheduled-alarm.sh'), result],
        environment: {
          'PATH': '${p.join(temp.path, 'bin')}:${Platform.environment['PATH']}',
          'FAKE': fake.path,
          'GITHUB_REPOSITORY': 'owner/repo',
          'RUN_ID': '42',
          'RUN_URL': 'https://github.com/owner/repo/actions/runs/42',
          'GITHUB_STEP_SUMMARY': summary.path,
          ...words['mutation.yml']!,
        },
      );
    }

    List<String> calls() {
      final file = File(p.join(fake.path, 'calls'));
      return file.existsSync() ? file.readAsLinesSync() : [];
    }

    String summary() =>
        File(p.join(temp.path, 'summary.md')).readAsStringSync();

    test('a failed night with no issue open opens one, naming the run and '
        'the jobs that failed', () {
      final run = alarm('failed');
      expect(run.exitCode, 0, reason: '${run.stderr}');
      final created = calls().where(
        (c) => c.contains('repos/owner/repo/issues '),
      );
      expect(created, hasLength(1));
      final body = File(p.join(fake.path, 'created')).readAsStringSync();
      expect(body, contains('title=Nightly mutation score failed'));
      expect(body, contains('https://github.com/owner/repo/actions/runs/42'));
      expect(body, contains('- area (budget): failure'));
      expect(body, contains('- area (domain): cancelled'));
      // What to do about it, the code's marks as they are.
      expect(body, contains('The nightly mutation run failed: https://'));
      expect(body, contains('(`survived: ...`)'));
      expect(body, isNot(contains('area (core)')));
      expect(run.stdout, contains('::error::'));
      expect(run.stdout, contains('opened #101'));
      expect(summary(), contains('- area (budget): failure'));
    });

    test('a failed night with the issue open comments on the oldest one '
        'and opens none', () {
      issues(open);
      final run = alarm('failed');
      expect(run.exitCode, 0, reason: '${run.stderr}');
      expect(
        calls().where(
          (c) => c.startsWith('api repos/owner/repo/issues/7/comments'),
        ),
        hasLength(1),
      );
      expect(calls().where((c) => c.contains('-f title=')), isEmpty);
      expect(calls().where((c) => c.contains('-X PATCH')), isEmpty);
      final body = File(p.join(fake.path, 'commented')).readAsStringSync();
      expect(body, contains('Failed again.'));
      expect(body, contains('- area (budget): failure'));
    });

    test('the jobs unreadable: the issue is opened all the same', () {
      File(p.join(fake.path, 'jobs.fail')).writeAsStringSync('HTTP 403');
      final run = alarm('failed');
      expect(run.exitCode, 0, reason: '${run.stderr}');
      final body = File(p.join(fake.path, 'created')).readAsStringSync();
      expect(body, contains('the jobs could not be read'));
    });

    test('an issue that cannot be opened fails the step, never silently', () {
      File(p.join(fake.path, 'create.fail')).writeAsStringSync('HTTP 403');
      expect(alarm('failed').exitCode, isNot(0));
      File(p.join(fake.path, 'issues.fail')).writeAsStringSync('HTTP 500');
      expect(alarm('failed').exitCode, isNot(0));
    });

    test('a night that passes again comments on the open issue and closes '
        'it', () {
      issues(open);
      final run = alarm('passed');
      expect(run.exitCode, 0, reason: '${run.stderr}');
      expect(
        calls(),
        contains(startsWith('api repos/owner/repo/issues/7/comments')),
      );
      expect(
        calls(),
        contains('api -X PATCH repos/owner/repo/issues/7 -f state=closed'),
      );
      expect(summary(), contains('passed'));
    });

    test('a night that passes with no issue open changes nothing', () {
      final run = alarm('passed');
      expect(run.exitCode, 0, reason: '${run.stderr}');
      expect(calls().where((c) => c.contains(' -f ')), isEmpty);
    });

    test('anything but failed or passed is refused', () {
      expect(alarm('success').exitCode, 2);
      expect(calls(), isEmpty);
    });
  });
}

/// A fake `gh` for scheduled-alarm.sh: lists the issues in
/// $FAKE/issues.json and the run's jobs in $FAKE/jobs.json (each failing
/// when $FAKE/<name>.fail exists), keeps what a new issue and a comment
/// were sent in $FAKE/created and $FAKE/commented (create.fail fails the
/// creating), answers 101 for a new issue's number, and logs every call
/// to $FAKE/calls.
const _fakeGh = r'''#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
[ "$1" = api ] || { echo "fake gh: unexpected $*" >&2; exit 2; }
shift
jq_expr=''
path=''
method=GET
fields=()
while [ $# -gt 0 ]; do
  case "$1" in
    --paginate) ;;
    --jq) jq_expr="$2"; shift ;;
    -X) method="$2"; shift ;;
    -f) fields+=("$2"); method="${method/GET/POST}"; shift ;;
    -*) echo "fake gh: unexpected $1" >&2; exit 2 ;;
    *) path="$1" ;;
  esac
  shift
done
answer() {
  if [ -n "$jq_expr" ]; then jq -r "$jq_expr" <<< "$1"; else echo "$1"; fi
}
case "$method $path" in
  'GET repos/owner/repo/issues?state=open&per_page=100')
    if [ -f "$FAKE/issues.fail" ]; then cat "$FAKE/issues.fail" >&2; exit 1; fi
    answer "$(cat "$FAKE/issues.json")" ;;
  'GET repos/owner/repo/actions/runs/42/jobs')
    if [ -f "$FAKE/jobs.fail" ]; then cat "$FAKE/jobs.fail" >&2; exit 1; fi
    answer "$(cat "$FAKE/jobs.json")" ;;
  'POST repos/owner/repo/issues')
    if [ -f "$FAKE/create.fail" ]; then cat "$FAKE/create.fail" >&2; exit 1; fi
    printf '%s\n' "${fields[@]}" > "$FAKE/created"
    answer '{"number": 101}' ;;
  'POST repos/owner/repo/issues/'*'/comments')
    printf '%s\n' "${fields[@]}" > "$FAKE/commented"
    answer '{}' ;;
  'PATCH repos/owner/repo/issues/'*)
    answer '{}' ;;
  *) echo "fake gh: unexpected $method $path" >&2; exit 2 ;;
esac
''';
