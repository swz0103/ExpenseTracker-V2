import 'dart:convert';

import 'package:core/foundation_values.dart' show PublicId;
import 'package:storage/storage.dart';

import '../models/models.dart';
import 'codec/category_refs.dart' show keptNames;
import 'codec/row_decoding.dart' show readableRecord;
import 'book_opening.dart' show DecodedBook;
import 'write_batch.dart' show Collection;

/// A category found to be the one a new book is given as `name`, renamed
/// by a version that did not keep what it stands for
/// ([Category.standsFor]): the one kept as `id` stands for it from now on.
typedef RenamedStarter = ({String id, String name});

/// The renamed starters of the book in [store] ([bookedNames]), as it
/// opens: for each name no category has and none stands for, the one
/// category that can only be it.
///
/// It looks as the starter did, was made in the same moment as another
/// starter, and is among the first records the book was given. No
/// category made since is all three: one a person makes is made on its
/// own, those of an imported file have no starter of another look beside
/// them, and those of a book from before categories had ids were all given
/// theirs at once, but after its records. Given another look, deleted, or
/// with two that could be it, the name is left as it is, and what is
/// under it is listed in 待檢查紀錄. So is a book with a category that
/// cannot be read: it may be the one called so.
///
/// Read only: what is found is written once the person was told
/// (`CategoryCommands.keepStanding`).
List<RenamedStarter> renamedStarters(EncryptedDatabase store) {
  final rows = store.rows(shelf: Collection.category.name);
  final kept = [for (final row in rows) readableRecord(row.body)];
  final taken = <String>{};
  for (final json in kept) {
    final names = keptNames(json);
    if (names == null) return const [];
    taken
      ..add(names.$2)
      ..addAll(names.$3);
  }
  final missing = [
    for (final name in bookedNames.keys)
      if (!taken.contains(name)) name,
  ];
  if (missing.isEmpty) return const [];

  final starters = {for (final s in starterCategories()) _lookOf(s): s.name};
  final first = {
    for (final row in store.rowsAfter(
      0,
      limit: starters.length + starterAccounts().length,
    ))
      if (row.shelf == Collection.category.name) row.id,
  };
  final given = [
    for (final json in kept)
      if ((json!['icon'], json['color'], json['income'] == true)
          case final look)
        if (starters[look] case final name?)
          if (json['id'] case final String id when PublicId.isOne(id))
            (id: id, name: name, at: PublicId.parse(id).madeAt),
  ];
  bool besideAnother(({String id, String name, int at}) c) => given.any(
    (other) =>
        other.name != c.name &&
        !_importedLook.contains(other.name) &&
        (other.at - c.at).abs() < 1000,
  );
  return [
    for (final name in missing)
      if ([
            for (final c in given)
              if (c.name == name && first.contains(c.id) && besideAnother(c)) c,
          ]
          case [final only])
        (id: only.id, name: name),
  ];
}

/// [shelves], the categories' rows with what each of [found] stands for, as
/// though kept so: what the book is read from.
Map<String, List<StoredRow>> standingIn(
  Map<String, List<StoredRow>> shelves,
  List<RenamedStarter> found,
) {
  if (found.isEmpty) return shelves;
  StoredRow standing(StoredRow row) {
    final names = [
      for (final f in found)
        if (f.id == row.id) f.name,
    ];
    if (names.isEmpty) return row;
    final json = readableRecord(row.body)!;
    final body = {
      ...json,
      'standsFor': [...?keptNames(json)?.$3, ...names],
    };
    return StoredRow(row.seq, row.shelf, row.id, jsonEncode(body));
  }

  final shelf = Collection.category.name;
  return {
    ...shelves,
    shelf: [for (final row in shelves[shelf]!) standing(row)],
  };
}

/// What to tell the person of a category found renamed: what is kept under
/// `name` is now under `into`, the category of `id`, and `records` of the
/// book's entries with it.
typedef Reconnected = ({String id, String name, String into, int records});

/// Each of [found] as it is in [book], read with them ([standingIn]).
List<Reconnected> reconnectedIn(DecodedBook book, List<RenamedStarter> found) {
  final entry = '${Collection.entry.name}/';
  return [
    for (final (:id, :name) in found)
      for (final c in book.categories)
        if (c.id == id)
          (
            id: id,
            name: name,
            into: c.name,
            records: [
              for (final MapEntry(:key, value: names) in book.namesOf.entries)
                if (key.startsWith(entry) && names.contains(name)) key,
              // A fee with no category of its own names none.
              if (name == feeCategory)
                for (final e in book.entries)
                  if (e.type == EntryType.transfer &&
                      e.fee > 0 &&
                      e.feeAs == null)
                    e.id,
            ].length,
          ),
  ];
}

/// The starters a category of an imported file can look like: it is given
/// the icon of one of these, and a colour in turn.
const _importedLook = {feeCategory, otherIncomeCategory};

(String, int, bool) _lookOf(Category c) => (c.icon, c.color, c.income);
