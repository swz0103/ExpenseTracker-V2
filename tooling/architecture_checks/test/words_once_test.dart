import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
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

  test("words the app's screens repeated are written once (review 159, "
      'R159-11)', () {
    // Each was once written out in three files; one constant now, which
    // the others name.
    const once = ['新增對象', '改用密碼', '沒有完成，請再試一次'];
    final where = {for (final word in once) word: <String>[]};
    for (final dir in ['apps/expense_tracker/lib', 'packages/design/lib']) {
      for (final f in Directory(p.join(root, dir)).listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        for (final literal in plainLiterals(f.readAsStringSync())) {
          where[literal]?.add(p.relative(f.path, from: root));
        }
      }
    }
    for (final MapEntry(key: word, value: files) in where.entries) {
      expect(files, hasLength(1), reason: word);
    }
  });

  test('the reading finds plain constants, not built ones', () {
    const code = '''
class W {
  static const a = '略過';
  static const String f = "繼續";
  static const g = '第一' '頁';
  static const h = "第二"
      '頁';
  static const c = Words.retry;
  static const d = '已用 \$n%';
  static const i = '已用 ' '\$n';
  static String e(int n) => '第 \$n 期';
  static final j = '不是常數';
  final k = '欄位';
}
const b = '再試一次';
const String l = r'原樣';
''';
    expect(plainConstants(code), [
      ('a', '略過'),
      ('f', '繼續'),
      ('g', '第一頁'),
      ('h', '第二頁'),
      ('b', '再試一次'),
      ('l', '原樣'),
    ]);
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
    for (final inside in [
      ['lib', 'src'],
      ['lib'],
    ])
      if (File(p.joinAll([m.path, ...inside, 'model', 'words.dart']))
          case final f when f.existsSync())
        f,
];

/// Each constant of [code], a top-level one or a class's, whose value is
/// a plain string: in single or double quotes, raw or not, with a type
/// or without, or adjacent strings joined (review 146 LOW-7). One built
/// of other constants or with `\$` in it is not.
List<(String, String)> plainConstants(String code) {
  final found = <(String, String)>[];
  final unit = parseString(content: code, throwIfDiagnostics: false).unit;
  unit.accept(_Constants(found));
  return found;
}

/// Every plain string of [code] (in quotes, joined or not, without `\$`),
/// wherever it is written; comments are not code.
List<String> plainLiterals(String code) {
  final found = <String>[];
  parseString(
    content: code,
    throwIfDiagnostics: false,
  ).unit.accept(_Literals(found));
  return found;
}

class _Literals extends RecursiveAstVisitor<void> {
  _Literals(this.found);

  final List<String> found;

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    if (node.parent is! AdjacentStrings) found.add(node.value);
    super.visitSimpleStringLiteral(node);
  }

  @override
  void visitAdjacentStrings(AdjacentStrings node) {
    if (node.stringValue case final value?) found.add(value);
    super.visitAdjacentStrings(node);
  }
}

class _Constants extends RecursiveAstVisitor<void> {
  _Constants(this.found);

  final List<(String, String)> found;

  @override
  void visitVariableDeclarationList(VariableDeclarationList node) {
    if (node.isConst) {
      for (final v in node.variables) {
        if (v.initializer case final StringLiteral words?) {
          if (words.stringValue case final value?) {
            found.add((v.name.lexeme, value));
          }
        }
      }
    }
    super.visitVariableDeclarationList(node);
  }
}
