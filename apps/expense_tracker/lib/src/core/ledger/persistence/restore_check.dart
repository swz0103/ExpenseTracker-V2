import 'package:core/app_core.dart' show Clock, SystemClock;
import 'package:storage/storage.dart';

import '../models/models.dart' show Category, isReceiptName;
import 'book_opening.dart'
    show categoriesOnLoops, draftShelf, goneShelf, parentLoopProblem;
import 'codec/book_settings_json.dart' show settingShelf;
import 'codec/category_refs.dart';
import 'codec/market_days.dart';
import 'codec/record_json.dart';
import 'codec/record_shape.dart';
import 'codec/row_decoding.dart';
import 'market_rows.dart';
import 'old_shapes_step.dart' show moveFromLostAccounts;
import 'record_version.dart';
import 'write_batch.dart';

// The checks of a backup's rows before it is restored: what
// `SqlLedgerDataSource.check`, `checkRestored` and `shelvesRead` are.
// Static, so a restore's worker runs them with no
// book open.

/// Throws a [FormatException] for a book restored into [staging] whose
/// categories are on a loop of parents: records that each read
/// alone ([checkRow]) but no book could be made of.
///
/// One restored [partly], without the records that were damaged, is put
/// right first: a record of an account lost is moved to 找不到的帳戶, as
/// one of an account not kept always was ([moveFromLostAccounts]), so its
/// amount still shows.
void checkRestoredBook(
  EncryptedDatabase staging, {
  bool partly = false,
  Clock clock = const SystemClock(),
}) {
  if (partly) {
    final today = clock.today().asUtcMidnight;
    staging.writeWith(
      (w) => moveFromLostAccounts(staging, w, today),
      counts: false,
    );
  }
  final rows = staging.rows(shelf: Collection.category.name);
  final json = decodeBodies([for (final r in rows) r.body]).values;
  final refs = CategoryRefs()
    ..fill([
      for (final j in json)
        if (j case {'id': final String id, 'name': final String name})
          (id, name),
    ]);
  final categories = <Category>[];
  for (final j in json) {
    if (j is! Map<String, Object?>) continue;
    // A later version's: set aside as the book opens, never read.
    if (_newer(j)) continue;
    categories.add(
      categoryFromJson(upgradeRecord(Collection.category.name, j), refs),
    );
  }
  if (categoriesOnLoops(categories).isNotEmpty) {
    throw const FormatException(parentLoopProblem);
  }
}

/// The shelves this version reads. A backup's row on any other is a
/// kind of record a later version keeps (forward compatibility): it is
/// restored as it is and left aside, never read or written over by
/// this version, and goes on in its backups.
final knownShelves = {
  for (final c in Collection.values) c.name,
  marketShelf,
  typedShelf,
  goneShelf,
  draftShelf,
  settingShelf,
};

/// Throws a [FormatException] naming the row, whatever its slip, for a
/// record this app cannot read or no version of it would write
/// ([shapeIssues]), so a backup with one is refused, not restored. A
/// row a later version wrote, on a shelf not among [knownShelves] or
/// of a later record version ([NewerRecord]), is let through: the book
/// sets it aside as it opens, and keeps it.
///
/// Each body is decoded once ([decodeChecked]): a restore checks every
/// record of the backup, on its worker.
void checkRow(String collection, String id, String body) {
  if (!knownShelves.contains(collection)) return;
  // Not JSON (null here) has no version to weigh: [_check] tells why.
  final json = decodeChecked(body);
  if (_newerRow(collection, json)) return;
  try {
    _check(collection, id, body, json);
  } on Object catch (slip) {
    final what = slip is FormatException ? slip.message : slip.runtimeType;
    throw FormatException('$collection $id: $what');
  }
}

/// Whether [json], a row of [collection] decoded, is a record of a later
/// record version than this one reads (for a form put aside, its
/// entry's).
bool _newerRow(String collection, Object? json) {
  if (json is! Map<String, Object?>) return false;
  final record = collection == draftShelf ? json['entry'] : json;
  return record is Map<String, Object?> && _newer(record);
}

/// Whether [record] is of a later record version ([NewerRecord]).
bool _newer(Map<String, Object?> record) =>
    (versionOf(record) ?? 0) > recordVersion;

void _check(String collection, String id, String body, Object? json) {
  if (collection == Collection.receipt.name) {
    if (!isReceiptName(body)) {
      throw const FormatException('receipt');
    }
    return;
  }
  if (json is! Map<String, Object?>) {
    throw FormatException('Unreadable $collection');
  }
  if (collection == draftShelf) {
    final entry = json['entry'];
    if (entry is! Map<String, Object?>) throw const FormatException('draft');
    entryFromJson(upgradeRecord(collection, entry));
    return;
  }
  if (collection == goneShelf) {
    if (json['at'] is! num) throw const FormatException('gone');
    return;
  }
  if (collection == marketShelf) {
    // The latest closes, the latest board, or a day's of both.
    if (id != 'quotes' && id != 'rates' && marketDayOf(id) == null) {
      throw FormatException(id);
    }
    checkMarketRow(id, json);
    return;
  }
  if (collection == typedShelf) {
    if (id != typedRow) throw FormatException(id);
    checkMarketRow(id, json);
    return;
  }
  checkRecord(collection, upgradeRecord(collection, json));
}
