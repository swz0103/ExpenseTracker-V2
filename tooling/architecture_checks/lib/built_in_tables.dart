/// The tables written into the app, such as tax rates and share splits, and
/// the day each was last held against its source: a line in the comment over
/// the table, so whoever changes it sees the day beside it.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

/// A table at [path] of the repository, [checked] on a day and to be looked
/// at again from [next] on.
final class BuiltInTable {
  const BuiltInTable(this.path, {required this.checked, required this.next});

  final String path;
  final DateTime checked;
  final DateTime next;

  bool dueOn(DateTime day) => !day.isBefore(next);

  @override
  String toString() =>
      '$path: last checked ${_written(checked)}, again from ${_written(next)}';

  static String _written(DateTime day) =>
      day.toIso8601String().substring(0, 10);
}

final _mark = RegExp('Last checked:');
final _line = RegExp(
  r'Last checked: (\d{4}-\d{2}-\d{2})\. Next check: (\d{4}-\d{2}-\d{2})\.',
);

/// The tables [text], the file at [path], says were checked. Throws a
/// [FormatException] for a line begun as one and not written as one, which
/// would otherwise never be due.
List<BuiltInTable> tablesIn(String path, String text) => [
  for (final mark in _mark.allMatches(text))
    switch (_line.matchAsPrefix(text, mark.start)) {
      final found? => _table(path, _day(found[1]!), _day(found[2]!)),
      null => throw FormatException(
        '$path: write "Last checked: 2027-01-02. Next check: 2027-07-01."',
      ),
    },
];

BuiltInTable _table(String path, DateTime checked, DateTime next) =>
    next.isAfter(checked)
    ? BuiltInTable(path, checked: checked, next: next)
    : throw FormatException('$path: its next check is not after the last');

/// Midnight UTC of the day [text] writes, which must be one of the calendar.
DateTime _day(String text) {
  final day = DateTime.parse('${text}T00:00:00Z');
  if (!day.toIso8601String().startsWith(text)) {
    throw FormatException('No such day', text);
  }
  return day;
}

final _retrieved = RegExp(
  r'retrieved[:,]?\s+(?:///?\s+)?\d{4}-\d{2}-\d{2}',
  caseSensitive: false,
);

/// Whether [text] says it was taken from a source on a day.
bool namesRetrieval(String text) => _retrieved.hasMatch(text);

/// The packages under [root], as paths of the repository.
List<String> packagesOf(String root) => [
  for (final top in const [
    'apps',
    'infrastructure',
    'modules',
    'packages',
    'tooling',
  ])
    ..._packagesIn(Directory(p.join(root, top)), root),
];

Iterable<String> _packagesIn(Directory at, String root) sync* {
  for (final dir in at.listSync().whereType<Directory>()) {
    if (File(p.join(dir.path, 'pubspec.yaml')).existsSync()) {
      yield p.split(p.relative(dir.path, from: root)).join('/');
    } else {
      yield* _packagesIn(dir, root);
    }
  }
}

/// Every Dart file the app is built from, of the packages under [root].
Iterable<File> libraryFiles(String root) sync* {
  for (final package in packagesOf(root)) {
    if (package.startsWith('tooling/')) continue;
    final lib = Directory(p.join(root, package, 'lib'));
    if (!lib.existsSync()) continue;
    for (final file in lib.listSync(recursive: true).whereType<File>()) {
      if (file.path.endsWith('.dart')) yield file;
    }
  }
}

/// Every table written into the app under [root].
List<BuiltInTable> builtInTables(String root) => [
  for (final file in libraryFiles(root))
    ...tablesIn(
      p.split(p.relative(file.path, from: root)).join('/'),
      file.readAsStringSync(),
    ),
];
