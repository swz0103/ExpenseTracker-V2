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

  test('the reader of a catch tells one dealt with from one let pass', () {
    expect(accounted('\n  ErrorLog.instance.record(\'x\', e, s);\n'), isTrue);
    expect(accounted('\n  rethrow;\n'), isTrue);
    expect(accounted('\n  throw StateError(\'x\');\n'), isTrue);
    expect(
      accounted('\n  // An unreadable file leaves the defaults.\n  return;\n'),
      isTrue,
    );
    // Nothing said, or a comment that says nothing of why.
    expect(accounted(''), isFalse);
    expect(accounted('\n  return null;\n'), isFalse);
    expect(accounted('\n  //\n  return;\n'), isFalse);
    expect(accounted('\n  // TODO: handle this\n'), isFalse);
    expect(accounted('\n  // ignore\n'), isFalse);
    expect(accounted('\n  // fixme\n'), isFalse);
    // A comment further down is not the block's reason.
    expect(accounted('\n  return;\n  // An unreadable file.\n'), isFalse);
    // Words that only look like a throw.
    expect(accounted('\n  thrower();\n'), isFalse);
  });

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
    expect(carried(_allSource()), isEmpty, reason: _carriedReason);
  });

  test('the types whose words the rule reads are those the log keeps '
      '(review 133 MED-1)', () {
    // Read from ErrorLog.describe and the classes beneath AppFault and
    // Error, so a fault named otherwise is not missed.
    expect(
      _keptTypes,
      containsAll([
        'DriveException',
        'KeepFailed',
        'AlertsLeftOut',
        'DeliveryFailed',
        'HttpRefused',
        'CsvFormatException',
        'FileSystemException',
        'PlatformException',
        'BackupException',
        'InvestmentException',
        'IsolateFault',
      ]),
    );
    expect(_keptTypes, isNot(contains('AppFault')));
    expect(_keptTypes, isNot(contains('ErrorLog')));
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

  test('the finder sees faults named otherwise, words joined with +, and '
      'what a fault\'s toString puts in (review 133 MED-1)', () {
    final dir = Directory.systemTemp.createTempSync('r133');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/x.dart')
      ..writeAsStringSync(
        "  throw DriveException(DriveProblem.refused, 'at \$name');\n"
        "  throw KeepFailed('\$name');\n"
        "  throw CsvFormatException('bad \$cell', 3);\n"
        "  throw AlertsLeftOut('\$name');\n"
        "  throw StateError('paid to ' + account.name);\n"
        "  throw 'no ' + name;\n"
        "  throw StateError(name + ' gone');\n"
        "  throw StateError('a' 'b' + 'c');\n"
        "  throw StateError('x \${a.length}');\n"
        "  throw FormatException('bad \$cell');\n"
        'final class Held implements AppFault {\n'
        '  @override\n'
        "  String toString() => 'Held(\$name, \${rows.length})';\n"
        '}\n'
        'final class Fine implements AppFault {\n'
        '  @override\n'
        "  String toString() => 'Fine(\${rows.length})';\n"
        '}\n'
        'final class Odd extends StateError {\n'
        "  Odd(this.name) : super('');\n"
        '  final String name;\n'
        '  @override\n'
        '  String toString() {\n'
        "    return 'Odd \$name';\n"
        '  }\n'
        '}\n'
        'final class Other {\n'
        "  String toString() => 'Other \$name';\n"
        '}\n'
        'final class Counted implements AppFault {\n'
        '  const Counted(this.count, this.problem);\n'
        '  final int count;\n'
        '  final DriveProblem problem;\n'
        '  @override\n'
        "  String toString() => 'Counted(\$count, \${problem.name})';\n"
        '}\n'
        'final class Shelved implements AppFault {\n'
        '  final String shelf;\n'
        '  @override\n'
        "  String toString() => 'Shelved(\$shelf)';\n"
        '}\n',
      );
    // A count and an enum's name are fixed words; a string field is not.
    expect(carried([file]), [
      for (final line in [1, 2, 3, 4, 5, 6, 7, 13, 23, 40])
        '${file.path}:$line',
    ]);
  });

  test('the finder sees words handed over in a variable (review 133 '
      'MED-1)', () {
    final dir = Directory.systemTemp.createTempSync('r133v');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/x.dart')
      ..writeAsStringSync(
        '  throw StateError(message);\n'
        '  throw StateError(describe(account));\n'
        '  throw message;\n'
        "  throw StateError('fixed');\n"
        '  throw UnsupportedError(\n'
        "    'fixed',\n"
        '  );\n'
        "  throw ArgumentError.value(count, 'count');\n"
        '  rethrow;\n'
        "  throw StateError(reply == null ? 'none' : 'failed');\n"
        '  // as [confirm] would throw it;\n'
        '  // Exception to error data: what ErrorLog.describe kept.\n'
        '  throw StateError(kept);\n',
      );
    expect(carried([file]), [
      for (final line in [1, 2, 3]) '${file.path}:$line',
    ]);
  });

  test('the finder sees words handed to the log, to Future.error, to any '
      'Error and to a kept type in a variable (review 135 LOW-2)', () {
    final dir = Directory.systemTemp.createTempSync('r135');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/x.dart')
      ..writeAsStringSync(
        "  ErrorLog.instance.record(ErrorSteps.lock, 'paid \$name');\n"
        "  return Future.error('no \$name');\n"
        '  throw ArgumentError(account.name);\n'
        '  throw RangeError(account.name);\n'
        '  throw KeepFailed(account.name);\n'
        '  throw DriveException(DriveProblem.refused, account.name);\n'
        '  throw LateError(name);\n'
        '  throw ConcurrentModificationError(account);\n'
        '  throw (name);\n'
        "  return Future<void>.error('no \$name');\n"
        // Fixed words, a raw string, a pattern, a caught error handed on
        // and a constructor's own parameters are not.
        "  throw StateError(r'\$name');\n"
        "  throw StateError('a' 'b' + 'c');\n"
        '  throw DriveException(DriveProblem.offline, ErrorLog.describe(e));\n'
        '  throw KeepFailed(error);\n'
        '  throw const BackupException(BackupProblem.tooLarge);\n'
        '  ErrorLog.instance.record(ErrorSteps.lock, error, stack);\n'
        '  return Future<void>.error(error, stack);\n'
        '  const KeepFailed(this.cause);\n'
        '  KeepFailed(cause: DataSourceException(cause: RowSetAside())) => 1,\n'
        '  throw ArgumentError.value(count, "count");\n'
        "  String toString() => 'KeepFailed(\$cause)';\n",
      );
    expect(carried([file]), [
      for (final line in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) '${file.path}:$line',
    ]);
  });

  test('the finder sees an error handed to completeError or Future.error '
      'in a variable, and a caught error\'s name given to an Error as its '
      'words (review 141 LOW-6)', () {
    final dir = Directory.systemTemp.createTempSync('r141');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/x.dart')
      ..writeAsStringSync(
        '  completer.completeError(account.name);\n'
        '  return Future.error(account.name);\n'
        '  return Future<void>.error(name, stack);\n'
        '  throw StateError(error);\n'
        '  return Future.error(StateError(e));\n'
        // A caught error handed on, with its stack, fixed words, and
        // words marked, are not.
        '  completer.completeError(error, stack);\n'
        '  return Future<void>.error(e, s);\n'
        "  completer.completeError(StateError('fixed'), stack);\n"
        '  throw KeepFailed(cause: error);\n'
        '  // Exception to error data: what ErrorLog.describe kept.\n'
        '  completer.completeError(kept);\n',
      );
    expect(carried([file]), [
      for (final line in [1, 2, 3, 4, 5]) '${file.path}:$line',
    ]);
  });

  test('the finder sees an error handed to a stream\'s addError in a '
      'variable (review 143 LOW-6)', () {
    final dir = Directory.systemTemp.createTempSync('r143');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/x.dart')
      ..writeAsStringSync(
        '  controller.addError(name);\n'
        '  sink.addError(account.name, stack);\n'
        '  controller..addError(name);\n'
        // A caught error handed on, fixed words, and words marked, are not.
        '  controller.addError(error, stack);\n'
        "  sink.addError(StateError('fixed'));\n"
        '  // Exception to error data: what ErrorLog.describe kept.\n'
        '  controller.addError(kept);\n',
      );
    expect(carried([file]), [
      for (final line in [1, 2, 3]) '${file.path}:$line',
    ]);
  });

  test('the finder sees an error handed to Stream.error or a zone\'s '
      'handleUncaughtError in a variable (review 147 LOW-3)', () {
    final dir = Directory.systemTemp.createTempSync('r147');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/x.dart')
      ..writeAsStringSync(
        '  return Stream<int>.error(account.name);\n'
        '  yield* Stream.error(name);\n'
        "  return Stream.error('no \$name');\n"
        '  zone.handleUncaughtError(name, stack);\n'
        '  Zone.current.handleUncaughtError(account.name, s);\n'
        '  parent.handleUncaughtError(zone, name, stack);\n'
        // A caught error handed on, with its stack, fixed words, and
        // words marked, are not; nor a zone's handler declared.
        '  return Stream<void>.error(error, stack);\n'
        '  yield* Stream.error(e, s);\n'
        "  return Stream.error(StateError('fixed'));\n"
        '  zone.handleUncaughtError(error, stack);\n'
        '  parent.handleUncaughtError(zone, error, stack);\n'
        '  ZoneSpecification(handleUncaughtError: (s, p, z, e, t) {});\n'
        '  // Exception to error data: what ErrorLog.describe kept.\n'
        '  Zone.current.handleUncaughtError(kept, s);\n',
      );
    expect(carried([file]), [
      for (final line in [1, 2, 3, 4, 5, 6]) '${file.path}:$line',
    ]);
  });

  test('the rule reads the packages too, not only the app', () {
    expect(
      _allSource().where((f) => f.path.contains('/infrastructure/vault/')),
      isNotEmpty,
    );
    expect(_enums, contains('KeyringError'));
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
/// (core/messages/backup_messages.dart).
const _elsewhere = <String>{
  'features/backup/model/drive_backup.dart',
  'features/captures/model/mail_box.dart',
};

const _carriedReason =
    "Put no data into an error's words (SEC-04): say a count, or mark the "
    'line "// Exception to error data: <why>"';

/// Every Dart file of the app, its modules and its packages.
/// Whether a catch block whose text is [body] deals with what it caught:
/// records it in the log, throws it (or another) on, or opens with a
/// comment that says why nothing needs doing; a bare `//`, or a note
/// left for later (TODO, FIXME, ignore), says nothing of why.
bool accounted(String body) {
  if (body.contains('ErrorLog.instance.record(')) return true;
  if (RegExp(r'\brethrow\b|\bthrow\b').hasMatch(body)) return true;
  final first = body
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
  if (!first.startsWith('//')) return false;
  final said = first.replaceFirst(RegExp(r'^/+\s*'), '');
  return said.length >= 8 &&
      !RegExp(r'^(todo|fixme|ignore)\b', caseSensitive: false).hasMatch(said);
}

List<File> _allSource() {
  final roots = {
    ...Layout.screenRoots,
    for (final group in ['../../packages', '../../infrastructure'])
      for (final p in Directory(group).listSync(recursive: true))
        if (p is File &&
            p.path.endsWith('/pubspec.yaml') &&
            !p.path.substring(group.length).contains('/.') &&
            Directory('${p.parent.path}/lib').existsSync())
          '${p.parent.path}/lib',
  };
  return [
    for (final root in roots)
      for (final f in Directory(root).listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f,
  ];
}

/// Each class of the source, with what its header names after its own
/// name (what it extends, implements or mixes in).
final Map<String, Set<String>> _supers = {
  for (final f in _allSource())
    for (final m in RegExp(
      r'\bclass\s+(\w+)(?:<[^{;]*?>)?([^{;]*)\{',
    ).allMatches(f.readAsStringSync()))
      m[1]!: {for (final n in RegExp(r'\b[A-Z]\w*').allMatches(m[2]!)) n[0]!},
};

/// The classes of the source beneath any of [roots], and [roots].
Set<String> _beneath(Set<String> roots) {
  final found = {...roots};
  for (var grew = true; grew;) {
    grew = false;
    for (final MapEntry(:key, :value) in _supers.entries) {
      if (!found.contains(key) && value.any(found.contains)) {
        grew = found.add(key) || grew;
      }
    }
  }
  return found;
}

/// The types whose words the error log keeps, read from what keeps them
/// (one source, review 133 MED-1): each type `ErrorLog.describe` keeps
/// words of (`CsvFormatException`'s message, `_ownPackages`'s, `AppFault`,
/// `Error`), and every class of the source beneath one, whatever it is
/// named.
final Set<String> _keptTypes = () {
  final log = File('lib/src/core/diagnostics/error_log.dart')
      .readAsStringSync();
  String part(String from, String to) {
    final at = log.indexOf(from);
    if (at < 0) throw StateError('ErrorLog.describe changed: no $from');
    return log.substring(at, log.indexOf(to, at));
  }

  final roots = <String>{};
  final typeName = RegExp(r'\b([A-Z]\w*)\(');
  for (final arm in part('final said = switch', '};').split('\n')) {
    final at = arm.indexOf('=>');
    if (at < 0 || arm.trimLeft().startsWith('//')) continue;
    if (arm.substring(at + 2).trim() == "'',") continue;
    roots.addAll(typeName.allMatches(arm.substring(0, at)).map((m) => m[1]!));
  }
  roots.addAll(
    typeName
        .allMatches(part('static bool _ownPackages', '_ => false'))
        .map((m) => m[1]!),
  );
  // A string thrown as it is (`throw '…'`) is seen apart ([_builds]).
  roots.remove('String');
  // The interfaces themselves are never built.
  return _beneath(roots)..removeAll({'AppFault', 'CarriedFault', 'Error'});
}();

/// The kept types ([_keptTypes]) whose `toString` is what the log keeps:
/// not a `CarriedFault`, whose words the log reads from its cause apart.
final Set<String> _ownWords = _keptTypes.difference(_beneath({'CarriedFault'}));

/// What builds an error whose words the log keeps: any `…Error` (the
/// SDK's among them, and `completeError`), `Future.error` and
/// `Stream.error`, a type the log
/// keeps the words of ([_keptTypes]), and a string thrown as it is.
///
/// It reads the words written there: what a string puts in (`$x`), and
/// what is joined to a string with `+`. Words passed in a variable are
/// not followed; an Error or kept type given anything but fixed words,
/// and a thrown variable, are seen instead ([_passed]), to be marked
/// where what they carry is fixed.
final RegExp _builds = RegExp(
  r'''(?<!['"])\b(?:\w*Error|(?:Future|Stream)(?:<[^>]*>)?\s*\.\s*error|'''
  '${(_keptTypes.toList()..sort()).join('|')}'
  r''')\s*(?:\.\w+)?\s*\(|\bthrow\s+(?=['"])''',
);

/// A string joined with `+` to what is not a string: [said] with each
/// string literal's insides left out.
bool _joined(String said) =>
    RegExp('\u0001\\s*\\+\\s*[^\u0001\\s]|[^\u0001\\s]\\s*\\+\\s*\u0001')
        .hasMatch(_bare(said));

/// [code] with each string literal in it as one mark (`\u0001`).
String _bare(String code) => code.replaceAll(
  RegExp(
    r"'(?:[^'\\]|\\.)*'"
    r'|"(?:[^"\\]|\\.)*"',
  ),
  '\u0001',
);

/// A choice between two strings, as [_bare] leaves it.
final _choice = RegExp('^[^?\u0001]*\\?\\s*\u0001\\s*:\\s*\u0001\\s*,?\\s*\$');

/// What a call's parentheses hold, from [from] just inside them.
String _argumentsAt(String text, int from) {
  var depth = 1;
  var i = from;
  while (i < text.length && depth > 0) {
    if (text[i] == '(') depth++;
    if (text[i] == ')') depth--;
    i++;
  }
  return text.substring(from, depth == 0 ? i - 1 : i);
}

/// Where a kept type of [text] says in its `toString` what is not plain
/// ([_plain]): the line its `toString` starts on.
Iterable<int> _toStringsIn(String text) sync* {
  for (final c in RegExp(r'\bclass\s+(\w+)([^{;]*)\{').allMatches(text)) {
    final names = RegExp(r'\b[A-Z]\w*').allMatches(c[2]!).map((n) => n[0]!);
    final kept =
        _ownWords.contains(c[1]) ||
        (!names.contains('CarriedFault') &&
            names.any(
              (n) =>
                  _ownWords.contains(n) ||
                  n == 'AppFault' ||
                  n.endsWith('Error'),
            ));
    if (!kept) continue;
    final body = _bodyAt(text, c.end - 1);
    final at = RegExp(r'String\s+toString\(\)\s*(=>|\{)').firstMatch(body);
    if (at == null) continue;
    final from = c.end + at.end;
    final said = at[1] == '=>'
        ? text.substring(from, text.indexOf(';', from))
        : _bodyAt(text, from - 1);
    final fields = {..._inherited(c[1]!), ..._fieldsOf(body)};
    if (_interpolations(said)
            .any((x) => !_plain.hasMatch(x) && !_fixed(x, fields)) ||
        _joined(said)) {
      yield '\n'.allMatches(text.substring(0, c.end + at.start)).length + 1;
    }
  }
}

/// The fields a class [body] declares, by name, with their types.
Map<String, String> _fieldsOf(String body) => {
  for (final m in RegExp(
    r'^\s*(?:late\s+)?final\s+([\w<>, ]+?)\??\s+(\w+)\s*(?:=[^;]*)?;',
    multiLine: true,
  ).allMatches(body))
    m[2]!: m[1]!,
};

/// Each class of the source with the fields its body declares.
final Map<String, Map<String, String>> _classFields = {
  for (final f in _allSource())
    for (final m in RegExp(
      r'\bclass\s+(\w+)[^{;]*\{',
    ).allMatches(f.readAsStringSync()))
      m[1]!: _fieldsOf(_bodyAt(m.input, m.end - 1)),
};

/// The fields of [name] and of the classes above it, by name.
Map<String, String> _inherited(String name, [int depth = 0]) => {
  if (depth < 8)
    for (final above in _supers[name] ?? const <String>{})
      ..._inherited(above, depth + 1),
  ...?_classFields[name],
};

/// The enums of the source: their names are fixed words.
final Set<String> _enums = {
  for (final f in _allSource())
    for (final m in RegExp(r'\benum\s+(\w+)').allMatches(f.readAsStringSync()))
      m[1]!,
};

/// Whether [x], a `$…` in a kept type's `toString`, says a fixed word:
/// a field (or a field's field) that is a number or a yes/no, an enum or
/// its name, or a kept type, whose own words the rule reads.
bool _fixed(String x, Map<String, String> fields) {
  final path = RegExp(r'^\$\{?(?:this\.)?([a-z_]\w*(?:\.\w+)*)\}?$')
      .firstMatch(x)?[1];
  if (path == null) return false;
  final parts = path.split('.');
  String? type = fields[parts.first];
  for (final (i, part) in parts.indexed.skip(1)) {
    if (type == null) return false;
    if (part == 'name' && i == parts.length - 1 && _enums.contains(type)) {
      return true;
    }
    type = _inherited(type)[part];
  }
  return type != null &&
      (const {'int', 'double', 'num', 'bool'}.contains(type) ||
          _enums.contains(type) ||
          _keptTypes.contains(type));
}

/// The text inside the braces that open at [open].
String _bodyAt(String text, int open) {
  var depth = 0;
  for (var i = open; i < text.length; i++) {
    if (text[i] == '{') depth++;
    if (text[i] == '}' && --depth == 0) return text.substring(open + 1, i);
  }
  return text.substring(open + 1);
}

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

/// [code] with each raw string (`r'…'`) emptied: it puts nothing in.
String _unraw(String code) =>
    code.replaceAll(RegExp(r'''(?<![\w$])r(?:'[^'\n]*'|"[^"\n]*")'''), "''");

/// The arguments of a call, as [_bare] leaves them, split where its own
/// commas are.
List<String> _arguments(String inside) {
  final bare = _bare(inside);
  final parts = <String>[];
  var depth = 0;
  var from = 0;
  for (var i = 0; i < bare.length; i++) {
    final c = bare[i];
    if ('([{'.contains(c)) depth++;
    if (')]}'.contains(c)) depth--;
    if (c == ',' && depth == 0) {
      parts.add(bare.substring(from, i).trim());
      from = i + 1;
    }
  }
  parts.add(bare.substring(from).trim());
  return [
    for (final p in parts)
      if (p.isNotEmpty) p,
  ];
}

/// Whether [argument] (as [_arguments] gives it) is fixed words: strings
/// (what they put in is read apart), a number, a yes/no or null, an
/// enum's value or its name, a count or a type, a choice between strings,
/// or what `ErrorLog.describe` keeps (already cleaned).
bool _fixedArgument(String argument, {bool caught = true}) {
  // A constructor's own parameters, and a pattern's (`:final x`), build
  // nothing.
  if (RegExp(
    r'^[{\[]?\s*(?:required\s+)?(?:(?:this|super)\.|[A-Z][\w<>?, ]*\s+\w+\s*(?:=|$))|^:?\s*final\s',
  ).hasMatch(argument)) {
    return true;
  }
  final value = argument.replaceFirst(RegExp(r'^\w+\s*:\s*'), '');
  // A caught error handed on as the cause, or to `completeError` and
  // `Future.error`: the log reads its words by its own type. Known by its
  // name alone (the rule reads no types): one of these names holding a
  // String would pass, so they are kept for caught errors
  // (docs/conventions.md). An Error is built with words, never with a
  // caught error: there it counts as words (review 141 LOW-6).
  if (caught && RegExp(r'^(?:error|cause|e|err)$').hasMatch(value)) {
    return true;
  }
  // A fault built of fixed words.
  final built = RegExp(r'^(?:const\s+)?([A-Z]\w*)(?:\.\w+)?\((.*)\)$')
      .firstMatch(value);
  if (built != null) {
    final words = built[1]!.endsWith('Error');
    return _arguments(built[2]!)
        .every((a) => _fixedArgument(a, caught: !words));
  }
  if (RegExp('^\u0001(?:\\s*\\+?\\s*\u0001)*\$').hasMatch(value)) {
    return true;
  }
  if (RegExp(r'^-?\d[\d_.]*$|^(?:true|false|null)$').hasMatch(value)) {
    return true;
  }
  if (RegExp(r'^[\w.]+\.(?:length|runtimeType)$').hasMatch(value)) return true;
  if (RegExp(r'^ErrorLog\.describe\(').hasMatch(value)) return true;
  if (_choice.hasMatch(value)) return true;
  final constant = RegExp(r'^([A-Z]\w*)\.\w+(?:\.name)?$').firstMatch(value);
  return constant != null && _enums.contains(constant[1]);
}

/// The places in [files] that put data into an error's words, as
/// `path:line`: a `$` in a string literal among what builds the error.
List<String> carried(Iterable<File> files) => [
  for (final f in files)
    for (final at in {..._carriedIn(f.readAsStringSync())}.toList()..sort())
      if (!excusedAt(f.readAsLinesSync(), at - 1, 'error data'))
        '${f.path}:$at',
];

Iterable<int> _carriedIn(String source) sync* {
  final text = _unraw(source);
  for (final m in _builds.allMatches(text)) {
    final String said;
    if (m[0]!.startsWith('throw')) {
      final end = text.indexOf(';', m.end);
      said = text.substring(m.end, end < 0 ? text.length : end);
    } else {
      said = _argumentsAt(text, m.end);
    }
    if (_interpolations(said).any((x) => !_plain.hasMatch(x)) ||
        _joined(said)) {
      yield '\n'.allMatches(text.substring(0, m.start)).length + 1;
    }
  }
  for (final m in _passed.allMatches(text)) {
    final start = text.lastIndexOf('\n', m.start) + 1;
    if (text.substring(start, m.start).trimLeft().startsWith('//')) continue;
    if (!m[0]!.startsWith('throw') && _handsFixed(m, text)) continue;
    yield '\n'.allMatches(text.substring(0, m.start)).length + 1;
  }
  // A string handed to the log as the error: it keeps a String whole.
  for (final m in RegExp(r'\.record\s*\(').allMatches(text)) {
    final inside = _argumentsAt(text, m.end);
    final said = _arguments(inside);
    if (said.length < 2 || !said[1].startsWith('\u0001')) continue;
    final second = inside.substring(inside.indexOf(',') + 1);
    if (_interpolations(second).any((x) => !_plain.hasMatch(x)) ||
        _joined(second)) {
      yield '\n'.allMatches(text.substring(0, m.start)).length + 1;
    }
  }
  yield* _toStringsIn(text);
}

/// Words handed over in a variable or a call: an Error (`…Error(`) or a
/// kept type that takes words ([_takesWords]) built with anything but
/// fixed words ([_fixedArgument]), the error handed to `completeError`,
/// a stream's `addError` (review 143 LOW-6), `Future.error` (review 141
/// LOW-6), `Stream.error` or a zone's `handleUncaughtError` (review 147
/// LOW-3), and a thrown variable (`throw message;`, `throw (message);`).
final RegExp _passed = RegExp(
  r'''(?<![\w.'"$])(?:(?<error>[A-Z]\w*Error)|'''
  '${(_takesWords.toList()..sort()).join('|')}'
  r''')\s*\(|(?<hand>\.\s*(?:completeError|addError|(?<zone>handleUncaughtError))'''
  r'''|(?<![\w.'"$])(?:Future|Stream)(?:<[^>]*>)?\s*\.\s*error)\s*\('''
  r'''|\bthrow\s+\(*\s*[a-z_][\w.]*\s*\)*\s*;''',
);

/// Whether the call [m] of [_passed] is given fixed words: every
/// argument, or for `completeError`, `addError`, `Future.error`,
/// `Stream.error` and `handleUncaughtError` the error alone (the stack
/// follows it; a `ZoneDelegate`'s zone comes before it); an Error's never
/// a caught error by its name.
bool _handsFixed(RegExpMatch m, String text) {
  final arguments = _arguments(_argumentsAt(text, m.end));
  final skip = m.namedGroup('zone') != null && arguments.length > 2 ? 1 : 0;
  final given = m.namedGroup('hand') != null
      ? arguments.skip(skip).take(1)
      : arguments;
  final caught = m.namedGroup('error') == null;
  return given.every((a) => _fixedArgument(a, caught: caught));
}

/// The kept types whose words come from what they are built with: one
/// from outside the source (the SDK's, Flutter's), a fault whose cause
/// the log reads (a `CarriedFault`), and one whose `toString` puts in a
/// field of words ([_wordyToString]), marked where it says why (as
/// DriveException).
final Set<String> _takesWords = {
  for (final type in _keptTypes)
    if (!_classBodies.containsKey(type) ||
        _beneath({'CarriedFault'}).contains(type) ||
        _wordyToString(type))
      type,
};

/// Each class of the source with its body.
final Map<String, String> _classBodies = {
  for (final f in _allSource())
    for (final m in RegExp(
      r'\bclass\s+(\w+)[^{;]*\{',
    ).allMatches(f.readAsStringSync()))
      m[1]!: _bodyAt(m.input, m.end - 1),
};

/// Whether the `toString` of [type] (its own) puts in a field of words:
/// a `String`, or an `Object` it was handed.
bool _wordyToString(String type) {
  final body = _classBodies[type]!;
  final at = RegExp(r'String\s+toString\(\)\s*(=>|\{)').firstMatch(body);
  if (at == null) return false;
  final said = at[1] == '=>'
      ? body.substring(at.end, body.indexOf(';', at.end))
      : _bodyAt(body, at.end - 1);
  final fields = _inherited(type);
  return _interpolations(said).any(
    (x) => RegExp(r'(?<![\w.])[a-z_]\w*')
        .allMatches(x)
        .any(
          (m) => const {'String', 'Object', 'dynamic'}.contains(fields[m[0]]),
        ),
  );
}
