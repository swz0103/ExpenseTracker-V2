import 'dart:io';

/// A field of a kind of record as docs/architecture/records.md tells it.
typedef DocField = ({String type, bool always, String? since});

/// docs/architecture/records.md as its tables say it: the fields of each
/// kind of record, by the kind's name in the book.
final class RecordsDoc {
  RecordsDoc._(this.sections, this.fields);

  factory RecordsDoc.read() {
    final sections = <String, String>{};
    String? kind;
    for (final line in File(
      '../../docs/architecture/records.md',
    ).readAsLinesSync()) {
      if (line.startsWith('## ')) {
        kind = RegExp(r'^## .* `(\w+)`$').firstMatch(line)?.group(1);
        if (kind != null) sections[kind] = '';
      } else if (kind != null) {
        sections[kind] = '${sections[kind]}$line\n';
      }
    }
    return RecordsDoc._(sections, {
      for (final MapEntry(:key, :value) in sections.entries)
        key: _fieldsOf(value),
    });
  }

  /// The text under each kind's heading.
  final Map<String, String> sections;

  final Map<String, Map<String, DocField>> fields;

  static final _name = RegExp(r'`(\w+)`');

  static Map<String, DocField> _fieldsOf(String section) {
    final fields = <String, DocField>{};
    for (final line in section.split('\n')) {
      if (!line.startsWith('| `')) continue;
      final [_, names, types, told, since, _] = [
        for (final cell in line.split('|')) cell.trim(),
      ];
      final each = types.split('、');
      for (final (i, name) in _name.allMatches(names).indexed) {
        fields[name.group(1)!] = (
          // One type for all of them, or one each.
          type: each.length == 1 ? each.single : each[i],
          always: told.startsWith('必有'),
          since: since.isEmpty ? null : since,
        );
      }
    }
    return fields;
  }

  static final _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// What of [json], a row of [kind] as the book keeps it, is not as the
  /// page says: a field it does not name, or one of another type.
  List<String> problems(String kind, Map<String, Object?> json) => [
    for (final MapEntry(key: name, :value) in json.entries)
      if (name != '_v' && name != '_at')
        if (fields[kind]?[name] case final field?)
          if (!switch (field.type) {
            '文字' => value is String,
            '整數' || '金額' || '元' => value is int,
            '小數' => value is num,
            '是否' => value is bool,
            '清單' => value is List,
            '物件' => value is Map,
            '日期' => value is String && _day.hasMatch(value),
            _ => false,
          })
            '$kind.$name: $value is no ${field.type}'
          else
            ...const []
        else
          '$kind.$name is not on the page',
  ];
}
