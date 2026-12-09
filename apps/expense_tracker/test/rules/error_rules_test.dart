import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/layout.dart';
import '../support/rule_exceptions.dart';

/// An error that is caught must not pass unseen: docs/conventions.md.
/// Every `catch` block in `lib` does one of three things: records the
/// error in the `ErrorLog`, throws it on, or says in a comment on its first
/// line why nothing needs doing, such as a file that cannot be read
/// leaving the defaults.
void main() {
  final clause = RegExp(
    r'\}\s*(?:on\s+[\w<>?, ]+?\s+)?catch\s*\([^)]*\)\s*\{|\}\s*on\s+[\w<>?]+\s*\{',
  );

  /// The text between the braces of the block that opens at [open].
  String block(String text, int open) {
    var depth = 0;
    for (var i = open; i < text.length; i++) {
      if (text[i] == '{') depth++;
      if (text[i] == '}' && --depth == 0) return text.substring(open + 1, i);
    }
    return text.substring(open + 1);
  }

  bool accounted(String body) {
    if (body.contains('ErrorLog.instance.record(')) return true;
    if (RegExp(r'\brethrow\b|\bthrow\b').hasMatch(body)) return true;
    final first = body
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return first.startsWith('//');
  }

  test('a caught error is recorded, thrown on, or explained', () {
    final unseen = <String>[];
    for (final f in Layout.screenFiles()) {
      final text = f.readAsStringSync();
      for (final m in clause.allMatches(text)) {
        final body = block(text, m.end - 1);
        if (accounted(body)) continue;
        final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
        unseen.add('${f.path}:$line');
      }
    }
    if (unseen.isNotEmpty) {
      fail(
        'Record these in ErrorLog.instance.record(...), rethrow, or start '
        'the block with a comment that says why nothing is needed:\n'
        '${unseen.join('\n')}',
      );
    }
  });

  test('an error is never put into a message as it is', () {
    // Its own words can hold a path or what the person wrote; say it with
    // ErrorLog.describe(error), which takes those out. Tests of the error
    // by its text (`'$error'.contains(...)`) are let through, and a line
    // marked `Exception to error words` (rule_exceptions.dart).
    final raw = RegExp(r'\$\{?(error|err|e)\}?(?![A-Za-z0-9_.(])');
    final said = <String>[];
    for (final f in Layout.screenFiles()) {
      if (f.path.contains('/core/diagnostics/')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        if (!raw.hasMatch(line) || line.contains('.contains(')) continue;
        if (excusedAt(lines, i, 'error words')) continue;
        said.add('${f.path}:${i + 1}');
      }
    }
    if (said.isNotEmpty) {
      fail(
        'Use ErrorLog.describe(error), not the error itself:\n${said.join('\n')}',
      );
    }
  });

  // D84: no technical words reach the person. An error becomes words only
  // in core/messages/problem_messages.dart (describeProblem, problemNote,
  // failureNote), which never say the error itself.
  final source = [...Layout.screenFiles()];

  /// The lines of [files] matching [pattern], not in a comment, not
  /// excused as `Exception to error words`, outside [_elsewhere].
  List<String> found(Iterable<File> files, RegExp pattern) => [
    for (final f in files)
      if (!_elsewhere.any(f.path.endsWith))
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (!line.trimLeft().startsWith('//') &&
              pattern.hasMatch(line) &&
              !excusedAt(f.readAsLinesSync(), i, 'error words'))
            '${f.path}:${i + 1}',
  ];

  test('ErrorLog.describe is for the log, never the screen', () {
    final said = found(
      source.where((f) => !f.path.contains('/core/diagnostics/')),
      RegExp(r'ErrorLog\.describe\('),
    );
    expect(
      said,
      isEmpty,
      reason:
          'Tell the person with problemNote/failureNote; ErrorLog.describe '
          'only where it goes to a log or a file, marked so',
    );
  });

  test('describeProblem is a sentence of its own, not put after words', () {
    final said = found(source, RegExp(r'\$\{\s*describeProblem\('));
    expect(
      said,
      isEmpty,
      reason: "Use problemNote('what did not happen', error)",
    );
  });

  test('a screen never says an exception\'s own message or code', () {
    final screens = source.where(
      // The adapters under app/android read a platform error's code to
      // sort it; they show nothing.
      (f) =>
          f.path.contains('/ui/') ||
          (f.path.contains(Layout.appDir) && !f.path.contains('/android/')),
    );
    final said = found(
      screens,
      RegExp(r'\b(error|e|err|exception|problem)\.(message|code|osError)\b'),
    );
    expect(said, isEmpty, reason: 'Say it with problemNote or failureNote');
  });

  // SEC-04: the log keeps an Error's own words, cleaned of numbers,
  // quotes, paths and what is not plain ASCII, so an English name put
  // into them (an account, a payee, a stock's code) would stay in what
  // the person copies out of 診斷紀錄. The words of an Error, a fault and
  // a package's own exception are fixed, then: a count (`.length`) or a
  // type (`.runtimeType`) may go in; anything else only where a mark
  // `Exception to error data: <why it is never the person's>` says why.
  test('an error\'s words carry no data of the book', () {
    final roots = {
      ...Layout.screenRoots,
      for (final group in ['../../packages', '../../infrastructure'])
        for (final p in Directory(group).listSync())
          if (p is Directory && Directory('${p.path}/lib').existsSync())
            '${p.path}/lib',
    };
    final files = [
      for (final root in roots)
        for (final f in Directory(root).listSync(recursive: true))
          if (f is File && f.path.endsWith('.dart')) f,
    ];
    expect(carried(files), isEmpty, reason: _carriedReason);
  });

  test('the finder of data in an error\'s words', () {
    final dir = Directory.systemTemp.createTempSync('sec04');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/x.dart')
      ..writeAsStringSync(
        "  throw StateError('paid to \${account.name}');\n"
        "  StateError('closes of \${codes.join(', ')}'\n"
        "      ' set aside');\n"
        "  throw ArgumentError('\${a.length} for \${b.runtimeType}');\n"
        "  throw 'no \$name';\n"
        '  // Exception to error data: an enum\'s name.\n'
        "  StateError('state: \${result.state}');\n"
        "  BackupException.of(kind, 'at \$where');\n"
        "  StateError('fixed words');\n",
      );
    expect(carried([file]), [
      '${file.path}:1',
      '${file.path}:2',
      '${file.path}:5',
      '${file.path}:8',
    ]);
  });

  test('the finder sees raw errors and lets marked ones through', () {
    final dir = Directory.systemTemp.createTempSync('d84');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/x.dart')
      ..writeAsStringSync(
        "  a('\${ErrorLog.describe(error)}');\n"
        '  // Exception to error words: into a file.\n'
        '  b(ErrorLog.describe(error));\n',
      );
    expect(found([file], RegExp(r'ErrorLog\.describe\(')), ['${file.path}:1']);
  });
}

/// Files whose error words go elsewhere than the screen: DriveException
/// keeps Drive's answer (ErrorLog.describe) in its detail, for the log
/// only; the screens say a DriveProblem through driveNote
/// (backup/model/restore_sources.dart).
const _elsewhere = <String>{'features/backup/model/drive_backup.dart'};

const _carriedReason =
    "Put no data into an error's words (SEC-04): say a count, or mark the "
    'line "// Exception to error data: <why>"';

/// What builds an error whose words the log keeps: an Error, an app
/// fault, the app's packages' own exceptions (ErrorLog._ownPackages), and
/// a string thrown as it is.
final _builds = RegExp(
  r'''(?<!['"])\b(?:\w*Error|\w*Fault|BackupException|KeyringException|'''
  r'VaultException|StorageUnavailable|MoneyException|FxException|'
  r'CreditCardException|InvestmentException)\s*(?:\.\w+)?\s*\(|'
  r'''\bthrow\s+(?=['"])''',
);

/// What [code] puts into its strings: each `${…}` whole, with the braces
/// inside it, and each `$name`; a `\$` is a dollar sign.
Iterable<String> _interpolations(String code) sync* {
  for (var i = 0; i < code.length - 1; i++) {
    if (code[i] != r'$' || (i > 0 && code[i - 1] == r'\')) continue;
    if (code[i + 1] == '{') {
      var depth = 0;
      var j = i + 1;
      for (; j < code.length; j++) {
        if (code[j] == '{') depth++;
        if (code[j] == '}' && --depth == 0) break;
      }
      yield code.substring(i, j < code.length ? j + 1 : code.length);
      i = j;
    } else {
      final name = RegExp(r'[A-Za-z_]\w*').matchAsPrefix(code, i + 1);
      if (name != null) yield code.substring(i, name.end);
    }
  }
}

/// What may be put into an error's words: a count or a type.
final _plain = RegExp(r'^\$\{[\w.]+\.(?:length|runtimeType)\}$');

/// The places in [files] that put data into an error's words, as
/// `path:line`: a `$` in a string literal among what builds the error.
List<String> carried(Iterable<File> files) => [
  for (final f in files)
    for (final at in _carriedIn(f.readAsStringSync()))
      if (!excusedAt(f.readAsLinesSync(), at - 1, 'error data'))
        '${f.path}:$at',
];

Iterable<int> _carriedIn(String text) sync* {
  for (final m in _builds.allMatches(text)) {
    final String said;
    if (m[0]!.startsWith('throw')) {
      final end = text.indexOf(';', m.end);
      said = text.substring(m.end, end < 0 ? text.length : end);
    } else {
      var depth = 1;
      var i = m.end;
      while (i < text.length && depth > 0) {
        if (text[i] == '(') depth++;
        if (text[i] == ')') depth--;
        i++;
      }
      said = text.substring(m.end, i);
    }
    if (_interpolations(said).any((x) => !_plain.hasMatch(x))) {
      yield '\n'.allMatches(text.substring(0, m.start)).length + 1;
    }
  }
}
