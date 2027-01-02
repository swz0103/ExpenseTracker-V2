import 'dart:convert' show jsonEncode;

import 'package:storage/storage.dart';

import 'book_migrations.dart' show budgetKeyAfter;
import 'codec/category_refs.dart';
import 'codec/record_json.dart' show adjustmentMarked;
import 'codec/row_decoding.dart' show readableRecord;
import 'quarantine.dart';
import 'write_batch.dart';

/// A category whose name is its own from now on: its `id`, and that of the
/// one that `stood` for the name until now, if one did.
typedef Claimed = ({String id, String? stood});

/// The records kept naming a category by name, noted as the book is read
/// and written, so a category made or renamed later reaches them: each is
/// to name it by id from then on. Few or none: a record names a
/// category by name only while no category has it.
///
/// Part of `SqlLedgerDataSource`'s reading and writing of the rows, kept
/// here so that file stays the one that reads and writes;
/// every note is made by it, on the screen's isolate.
final class NamedByName {
  NamedByName(this._store, this._aside, this._refs);

  final RowStore _store;

  /// The rows set aside as the book opened: never written over.
  final Quarantine _aside;

  /// Which category each id stands for, as the records are read and kept.
  final CategoryRefs _refs;

  /// The records kept naming a category by name, by that name; and the
  /// names each of them names so, by `collection/key`.
  final _named = <String, Set<String>>{};
  final _namesOf = <String, Set<String>>{};

  /// The names [_indexNames] finds in a record, gathered by [_collectName].
  final _collected = <String>{};
  late final _collectName = _collect;
  String? _collect(String name) {
    _collected.add(name);
    return null;
  }

  /// Forgets every note, as the book is read again.
  void clear() {
    _named.clear();
    _namesOf.clear();
  }

  /// The categories of [batch] whose name stands for them from now on,
  /// newly made or renamed, by that name: the records kept naming it by
  /// name are to name it by id ([claim]). Each with the category that
  /// stood for the name until now, if one did, which is what showed them.
  Map<String, Claimed> claimed(WriteBatch batch) => {
    for (final c in batch.categories)
      if (_refs.idNamed(c.name) != c.id)
        c.name: (id: c.id, stood: _refs.standingFor(c.name)),
  };

  /// Notes the categories [json], the record kept as [id] of [shelf],
  /// names by name; none when it is dropped (null).
  void note(String shelf, String id, Map<String, Object?>? json) {
    final key = '$shelf/$id';
    for (final name in _namesOf.remove(key) ?? const <String>{}) {
      final keys = _named[name]!..remove(key);
      if (keys.isEmpty) _named.remove(name);
    }
    if (json != null) _indexNames(shelf, id, json);
  }

  /// Adds what [json] names by name to [_named], as the book is read.
  void _indexNames(String shelf, String id, Map<String, Object?> json) {
    // One collector for every record, not a closure made for each.
    namesToIds(shelf, json, _collectName);
    if (_collected.isEmpty) return;
    final names = {..._collected};
    _collected.clear();
    found('$shelf/$id', names);
  }

  /// Notes that the record [key] (`shelf/id`) names [names] by name.
  void found(String key, Set<String> names) {
    _namesOf[key] = names;
    for (final name in names) {
      (_named[name] ??= {}).add(key);
    }
  }

  /// Each record kept naming [name] by name names it by id instead, so
  /// a later rename reaches it; what to note once the write is
  /// kept is added to [after]. What was booked under the name and shown
  /// under the category standing for it stays under that one; what the
  /// person set on a name, a budget or what a category sits under, never
  /// was another's (`CategoryRefs.idNamed`).
  void claim(
    RowWriter w,
    String name,
    Claimed by,
    List<void Function()> after,
  ) {
    for (final key in List.of(_named[name] ?? const <String>{})) {
      final slash = key.indexOf('/');
      final shelf = key.substring(0, slash);
      final row = _store.row(shelf, key.substring(slash + 1));
      if (row == null || _aside.holds(row.shelf, row.id)) continue;
      final json = readableRecord(row.body);
      if (json == null) continue;
      final set =
          shelf == Collection.budget.name || shelf == Collection.category.name;
      final stood = set ? null : by.stood;
      final byId = namesToIds(
        shelf,
        stood == null ? json : adjustmentMarked(shelf, json),
        (n) => n == name ? stood ?? by.id : null,
      );
      if (byId == null) continue;
      var kept = row.id;
      if (shelf == Collection.budget.name) {
        kept = budgetKeyAfter(_store, row, byId);
        if (kept != row.id) w.drop(shelf, row.id);
      }
      w.put(shelf, kept, jsonEncode(byId));
      after.add(() {
        note(shelf, row.id, null);
        note(shelf, kept, byId);
      });
    }
  }
}
