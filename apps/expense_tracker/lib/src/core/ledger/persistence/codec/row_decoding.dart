import 'dart:convert';

import '../record_version.dart';

/// Rows' bodies as JSON, one by one: a body that is not JSON, or that
/// holds a number past what a number holds, is noted by its place, not
/// thrown, so the others are still read.
final class DecodedRows {
  DecodedRows._();

  /// Each body's JSON, by place; null for one in [failures].
  final values = <Object?>[];

  /// Why each body that cannot be read cannot, by place.
  final failures = <int, String>{};

  /// Notes that the body at [index] cannot be read, for [error].
  void record(int index, FormatException error) =>
      failures[index] = error.message;
}

/// How a body with a number past what a number holds is told
/// ([DecodedRows.failures]).
const numberTooLarge = 'a number too large';

/// Each of [bodies] decoded as JSON ([DecodedRows]).
DecodedRows decodeBodies(List<String> bodies) {
  final decoded = DecodedRows._();
  for (final (i, body) in bodies.indexed) {
    try {
      final json = jsonDecode(body);
      if (_endless(json)) throw const FormatException(numberTooLarge);
      decoded.values.add(json);
    } on FormatException catch (error) {
      // Not logged: the row is noted by place, and opening sets it aside.
      decoded.values.add(null);
      decoded.record(i, error);
    }
  }
  return decoded;
}

/// Whether [json] holds a number read as infinity (`1e999`, or hundreds
/// of digits): no app writes one, and JSON has no word for it, so a row
/// with it could not be written again with a change of its own. A
/// record's own `_v` is left to `versionOf`, which refuses such a one.
bool _endless(Object? json) => switch (json) {
  {'_v': double(isFinite: false)} => false,
  final Map<String, Object?> map => map.values.any(_endless),
  final List<Object?> list => list.any(_endless),
  final double number => !number.isFinite,
  _ => false,
};

/// How many bodies [decodeChecked] decoded on this isolate since the last
/// [reset], counted while asserts run: a restore's gate holds the
/// caller's isolate to none, and each record to one (review 155 R155-1).
abstract final class CheckDecodes {
  static var _count = 0;

  static int get count => _count;

  static void reset() => _count = 0;
}

/// [body] as JSON, null for one that cannot be read: what the check of a
/// record a backup holds weighs (`SqlLedgerDataSource.check`), each body
/// decoded once, counted ([CheckDecodes]).
Object? decodeChecked(String body) {
  assert(() {
    CheckDecodes._count++;
    return true;
  }());
  // Not thrown here: the check tells why the row cannot be read.
  return decodeBodies([body]).values.single;
}

/// The record [body] holds, when this version can read it as one: null
/// for a body that is not a JSON object, or that a later version wrote.
Map<String, Object?>? readableRecord(String body) {
  final json = decodeBodies([body]).values.single;
  if (json is! Map<String, Object?>) return null;
  final version = versionOf(json);
  return version == null || version > recordVersion ? null : json;
}
