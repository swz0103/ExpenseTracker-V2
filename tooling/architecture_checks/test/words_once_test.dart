import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// A word is written once (review 138 R138-7): among the app's
/// core/messages, the design system's words/ and each module's
/// lib/model/words.dart, no two constants hold the same plain string.
/// One that means the same is the other (`dueChannel = due`), or a shared
/// word of the design system's `Words`; the same letters meaning another
/// thing are listed in [_apart] with why.
void main() {
  final root = p.normalize(p.join(Directory.current.path, '..', '..'));

  test('no word is defined twice', () {
    final defined = <String, List<String>>{};
    for (final file in wordFiles(root)) {
      final name = p.relative(file.path, from: root).replaceAll(r'\', '/');
      for (final (constant, word) in plainConstants(file.readAsStringSync())) {
        (defined[word] ??= []).add('$name $constant');
      }
    }
    final twice = {
      for (final MapEntry(key: word, value: where) in defined.entries)
        if (where.length > 1 && !_apart.containsKey(word)) word: where,
    };
    expect(twice, isEmpty, reason: 'one constant names the other');
    // Each exception is still there: the list does not go stale.
    for (final word in _apart.keys) {
      expect(defined[word], hasLength(greaterThan(1)), reason: word);
    }
  });

  test('the reading finds plain constants, not built ones', () {
    const code = '''
  static const a = '略過';
const b = '再試一次';
  static const c = Words.retry;
  static const d = '已用 \$n%';
  static String e(int n) => '第 \$n 期';
''';
    expect(plainConstants(code), [('a', '略過'), ('b', '再試一次')]);
  });
}

/// The same letters, two meanings.
const _apart = {
  '記帳本':
      "the app's name, and the mark the backups already on a phone "
      'carry in their file names (backupMark)',
  '還原備份':
      "the diagnostics' heading of an unforeseen restore failure, "
      "and the load-failed page's button",
  '略過': "the tour's way out, and a recurring item's day let go",
};

/// The files that hold the words.
Iterable<File> wordFiles(String root) => [
  for (final dir in [
    'apps/expense_tracker/lib/src/core/messages',
    'packages/design/lib/words',
  ])
    for (final f in Directory(p.join(root, dir)).listSync())
      if (f is File && f.path.endsWith('.dart')) f,
  for (final m in Directory(p.join(root, 'modules')).listSync())
    if (File(p.join(m.path, 'lib', 'model', 'words.dart')) case final f
        when f.existsSync())
      f,
];

/// Each `const name = '…';` of [code] whose value is a plain string.
List<(String, String)> plainConstants(String code) => [
  for (final m in RegExp(
    r"^\s*(?:static\s+)?const\s+(\w+)\s*=\s*'([^'$\\]*)';",
    multiLine: true,
  ).allMatches(code))
    (m[1]!, m[2]!),
];
