import 'dart:convert';

import 'package:core/app_core.dart';
import 'package:storage/storage.dart';

import 'book_opening.dart' show draftShelf, goneShelf;
import 'category_names.dart';
import 'codec/book_settings_json.dart';
import 'codec/category_refs.dart';
import 'codec/record_fields.dart';
import 'codec/capture_json.dart';
import 'codec/goal_json.dart';
import 'codec/record_json.dart';
import 'codec/row_decoding.dart';
import 'quarantine.dart';
import 'record_version.dart';
import 'trash_clock_kept.dart';
import 'write_batch.dart';

/// The collections whose deletions are noted on the shelf of deletions
/// ([goneShelf]).
const _noted = {
  Collection.account,
  Collection.category,
  Collection.entry,
  Collection.budget,
  Collection.recurring,
  Collection.goal,
  Collection.capture,
};

/// The collections an undo puts records back into, at the place they
/// were taken from (D119): an entry comes back from the trash, where it
/// keeps its place by being moved (D75).
const _putBackable = {
  Collection.account,
  Collection.category,
  Collection.budget,
  Collection.recurring,
  Collection.goal,
};

/// The rows a [WriteBatch] puts, moves and drops in the store: made by
/// `SqlLedgerDataSource` for each change it writes, at once or on a
/// worker. Kept apart from it so that file is the one that reads and
/// writes (ARC-03, ADR-0015); what is noted here is noted on the screen's
/// isolate, as the rows are made and once they are kept.
final class BatchRows {
  BatchRows(
    this._store,
    this._clock,
    this._refs,
    this._aside,
    this._names,
    this._trash,
  );

  final RowStore _store;

  /// The app's one clock: each row is stamped with the time it is made.
  final Clock _clock;

  /// Which category each id stands for, as the records are read and kept.
  final CategoryRefs _refs;

  /// The rows set aside as the book opened: never written over.
  final Quarantine _aside;

  /// The records kept naming a category by name.
  final NamedByName _names;

  /// The trash's count, which stamps each deletion noted.
  final BookTrashCount _trash;

  /// Where each record taken away this run stood in the order kept, by
  /// `shelf/id`: put back by an undo ([WriteBatch.putBack]), it goes
  /// there again (D119), as an entry back from the trash does (D75).
  final _droppedAt = <String, int>{};

  /// The rows [batch] puts in place, moves and drops, handed to [put],
  /// [move] and [drop] in the order they are written, a record at a time:
  /// an entry going to the trash, or coming back from it, is moved, so it
  /// keeps its place among the entries (D75); a record an undo puts back
  /// goes to [putAt] the place it was taken from (D119). It yields
  /// after each, so a caller may let the screen draw. What to note once
  /// they are kept is added to [after]. [claim] is the writer of a
  /// transaction under way, for the records that named a category by
  /// name; none when the batch claims none (a claiming batch is written
  /// at once).
  Iterable<void> fill(
    WriteBatch batch, {
    required void Function(String shelf, String id, String body) put,
    required void Function(String shelf, String id, String body, int seq) putAt,
    required void Function(String from, String shelf, String id, String body)
    move,
    required void Function(String shelf, String id) drop,
    required List<void Function()> after,
    RowWriter? claim,
  }) sync* {
    // Made as the first row is asked for, as the rows that follow are.
    final rows = _BatchWrite(
      this,
      batch,
      put: put,
      putAt: putAt,
      move: move,
      drop: drop,
      after: after,
    );
    yield* rows.records();
    yield* rows.dropped();
    yield* rows.settingsAndDrafts();
    rows.claim(claim);
  }

  /// The fields this version does not know of the record kept as [id] of
  /// [collection], to be written back with it; null when none. Read from
  /// the row about to be written over, at write time rather than as the
  /// book opens: few records are written, every record is read. An
  /// entry's go with it to the trash and back, so an entry's are looked
  /// for in its trash row too, and a trash row's entry in the entry row.
  Map<String, Object?>? _unknownOf(Collection collection, String id) {
    Map<String, Object?>? kept(Collection c) =>
        switch (_store.row(c.name, id)) {
          final row? => readableRecord(row.body),
          null => null,
        };
    switch (collection) {
      case Collection.entry:
        final json =
            kept(Collection.entry) ??
            switch (kept(Collection.trash)?['entry']) {
              final Map<String, Object?> entry => entry,
              _ => null,
            };
        return json == null ? null : unknownFields(collection.name, json);
      case Collection.trash:
        final trash = kept(Collection.trash);
        final entry = switch (trash?['entry']) {
          final Map<String, Object?> entry => entry,
          _ => kept(Collection.entry),
        };
        final inner = entry == null
            ? null
            : unknownFields(Collection.entry.name, entry);
        return {
          ...?(trash == null ? null : unknownFields(collection.name, trash)),
          'entry': ?inner,
        };
      case _:
        final json = kept(collection);
        return json == null ? null : unknownFields(collection.name, json);
    }
  }
}

/// One [WriteBatch] made into rows ([BatchRows.fill]).
final class _BatchWrite {
  _BatchWrite(
    this._rows,
    this._batch, {
    required this.put,
    required this.putAt,
    required this.move,
    required this.drop,
    required this.after,
  }) : _at = _rows._clock.now().value.millisecondsSinceEpoch,
       // Before the batch's categories are taken in, below.
       _claimed = _rows._names.claimed(_batch) {
    // A category, as the rest of the batch names it, first; and what a
    // dropped budget was kept under, before its category goes.
    for (final c in _batch.categories) {
      _rows._refs.set(c);
    }
    _budgetKeys = {
      for (final (collection, key) in _batch.dropped)
        if (collection == Collection.budget) key: _rows._refs.idOf(key) ?? key,
    };
    // An entry dropped and kept in the trash in the same change goes
    // there, and one kept again and dropped from the trash comes back.
    final droppedFrom = <Collection, Set<String>>{};
    for (final (collection, key) in _batch.dropped) {
      (droppedFrom[collection] ??= {}).add(key);
    }
    _toTrash = {
      for (final t in _batch.trash)
        if (droppedFrom[Collection.entry]?.contains(t.entry.id) ?? false)
          t.entry.id,
    };
    _fromTrash = {
      for (final e in _batch.entries)
        if (droppedFrom[Collection.trash]?.contains(e.id) ?? false) e.id,
    };
  }

  final BatchRows _rows;
  final WriteBatch _batch;
  final void Function(String shelf, String id, String body) put;
  final void Function(String shelf, String id, String body, int seq) putAt;
  final void Function(String from, String shelf, String id, String body) move;
  final void Function(String shelf, String id) drop;
  final List<void Function()> after;

  /// When the rows are made, in milliseconds since the epoch.
  final int _at;

  /// The categories whose name stands for them from now on.
  final Map<String, String> _claimed;

  /// What each budget dropped was kept under, by its category.
  late final Map<String, String> _budgetKeys;

  /// The entries moved to the trash, and back from it, in this change.
  late final Set<String> _toTrash;
  late final Set<String> _fromTrash;

  String _text(Collection collection, String id, Map<String, Object?> json) {
    final unknown = _rows._unknownOf(collection, id);
    if (unknown?.remove('entry') case final Map<String, Object?> inner) {
      json = {
        ...json,
        'entry': {...inner, ...json['entry']! as Map<String, Object?>},
      };
    }
    return jsonEncode({...?unknown, ...json, '_v': recordVersion, '_at': _at});
  }

  void _mayChange(String shelf, String id) {
    if (_rows._aside.holds(shelf, id)) {
      throw RowSetAside(shelf); // Exception to error data: a table.
    }
  }

  // What the data source notes of the rows written, once they are kept:
  // nothing of a write that throws.
  void _keep(Collection collection, String id, Map<String, Object?> json) {
    _mayChange(collection.name, id);
    final from = switch (collection) {
      Collection.trash when _toTrash.contains(id) => Collection.entry,
      Collection.entry when _fromTrash.contains(id) => Collection.trash,
      _ => null,
    };
    final row = '${collection.name}/$id';
    final place = _batch.putBack ? _rows._droppedAt[row] : null;
    if (place != null) {
      putAt(collection.name, id, _text(collection, id, json), place);
    } else if (from == null) {
      put(collection.name, id, _text(collection, id, json));
    } else {
      _mayChange(from.name, id);
      move(from.name, collection.name, id, _text(collection, id, json));
    }
    if (_noted.contains(collection)) {
      drop(goneShelf, '${collection.name}/$id');
    }
    after.add(() {
      _rows._droppedAt.remove(row);
      _rows._names.note(collection.name, id, json);
    });
  }

  /// The records the batch keeps, and its receipts.
  Iterable<void> records() sync* {
    final refs = _rows._refs;
    for (final a in _batch.accounts) {
      _keep(Collection.account, a.id, accountToJson(a, _batch.loans[a.id]));
      yield null;
    }
    for (final c in _batch.categories) {
      _keep(Collection.category, c.id, categoryToJson(c, refs));
      yield null;
    }
    for (final e in _batch.entries) {
      _keep(Collection.entry, e.id, entryToJson(e, refs));
      yield null;
    }
    for (final b in _batch.budgets) {
      _keep(
        Collection.budget,
        refs.idOf(b.category) ?? b.category,
        budgetToJson(b, refs),
      );
      yield null;
    }
    for (final r in _batch.recurring) {
      _keep(Collection.recurring, r.id, recurringToJson(r, refs));
      yield null;
    }
    for (final g in _batch.goals) {
      _keep(Collection.goal, g.id, goalToJson(g));
      yield null;
    }
    for (final c in _batch.captures) {
      _keep(Collection.capture, c.id, captureToJson(c));
      yield null;
    }
    for (final t in _batch.trash) {
      _keep(Collection.trash, t.entry.id, trashedToJson(t, refs));
      yield null;
    }
    for (final MapEntry(key: id, value: file) in _batch.receipts.entries) {
      if (file == null) {
        drop(Collection.receipt.name, id);
      } else {
        put(Collection.receipt.name, id, file);
      }
      yield null;
    }
  }

  /// The records the batch drops.
  Iterable<void> dropped() sync* {
    for (final (collection, name) in _batch.dropped) {
      final id = collection == Collection.budget ? _budgetKeys[name]! : name;
      _mayChange(collection.name, id);
      final moved = switch (collection) {
        Collection.entry => _toTrash.contains(id),
        Collection.trash => _fromTrash.contains(id),
        _ => false,
      };
      if (!moved) {
        // Where it stood, for an undo to put it back there.
        final seq = _putBackable.contains(collection)
            ? _rows._store.row(collection.name, id)?.seq
            : null;
        drop(collection.name, id);
        if (seq != null) {
          after.add(() => _rows._droppedAt['${collection.name}/$id'] = seq);
        }
      }
      if (_noted.contains(collection)) {
        put(goneShelf, '${collection.name}/$id', _rows._trash.note(_at));
      }
      if (collection == Collection.category) _rows._refs.remove(id);
      after.add(() => _rows._names.note(collection.name, id, null));
      yield null;
    }
  }

  /// The book's settings, each from its row as kept, in this same write;
  /// and the forms put aside.
  Iterable<void> settingsAndDrafts() sync* {
    for (final (id, body) in settingRowsOf(_batch, _at)) {
      _mayChange(settingShelf, id);
      put(settingShelf, id, body(_rows._store.row(settingShelf, id)?.body));
      yield null;
    }
    for (final MapEntry(key: tab, value: json) in _batch.drafts.entries) {
      if (json == null) {
        drop(draftShelf, tab);
      } else {
        put(draftShelf, tab, json);
      }
      yield null;
    }
  }

  /// The records that named a category by name, now to name it by id,
  /// in the transaction of [claim].
  void claim(RowWriter? claim) {
    if (_claimed.isEmpty) return;
    // Only a write at once claims: keep() sends no claiming batch apart.
    final w = claim!;
    for (final MapEntry(key: name, value: id) in _claimed.entries) {
      _rows._names.claim(w, name, id, after);
    }
  }
}
