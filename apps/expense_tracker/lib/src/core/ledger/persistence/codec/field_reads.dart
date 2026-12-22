import 'package:core/foundation_values.dart' show BusinessDate;

/// [read], with any slip in the JSON's shape a [FormatException].
T readRecord<T>(T Function() read) {
  try {
    return read();
  } on FormatException {
    rethrow;
  } on Object catch (error) {
    throw FormatException('Unreadable record: ${error.runtimeType}');
  }
}

/// A whole number; 0 when there is none.
int intOf(Object? value) => intOrNone(value) ?? 0;

// Each field read as its type, a slip named by its field. Written out for
// each type rather than through JsonFields' generic need: a book's every
// record comes through here, and the generic check cost a fifth more.

/// The words under a key that has to have them.
String needWords(Map<String, Object?> json, String key) => switch (json[key]) {
  final String value => value,
  final other => throw _slip(key, 'words', other),
};

/// The words under a key, if any.
String? wordsOrNone(Map<String, Object?> json, String key) =>
    switch (json[key]) {
      null => null,
      final String value => value,
      final other => throw _slip(key, 'words', other),
    };

/// The object under a key that has to have one.
Map<String, Object?> needObject(Map<String, Object?> json, String key) =>
    switch (json[key]) {
      final Map<String, Object?> value => value,
      final other => throw _slip(key, 'an object', other),
    };

/// The object under a key, if any.
Map<String, Object?>? objectOrNone(Map<String, Object?> json, String key) =>
    switch (json[key]) {
      null => null,
      final Map<String, Object?> value => value,
      final other => throw _slip(key, 'an object', other),
    };

/// The list under a key, if any.
List<Object?>? listOrNone(Map<String, Object?> json, String key) =>
    switch (json[key]) {
      null => null,
      final List<Object?> value => value,
      final other => throw _slip(key, 'a list', other),
    };

FormatException _slip(String key, String expected, Object? found) =>
    FormatException(
      '$key: expected $expected, found ${found?.runtimeType ?? 'nothing'}',
    );

/// Words that have to be there.
String wordsOf(Object? value) => switch (value) {
  final String words => words,
  _ => throw const FormatException('Expected words'),
};

/// A whole number, if any.
int? intOrNone(Object? value) => switch (value) {
  null => null,
  final int n => n,
  _ => throw const FormatException('Expected a whole number'),
};

/// A day as `2026-10-21`: the screens keep days as UTC midnights.
String dayText(DateTime d) => BusinessDate(d.year, d.month, d.day).toString();

/// The day [dayText] wrote, as the UTC midnight the screens keep.
DateTime dateOf(String text) {
  final day = BusinessDate.parse(text);
  return day.asUtcMidnight;
}
