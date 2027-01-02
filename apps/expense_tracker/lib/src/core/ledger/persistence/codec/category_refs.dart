import 'package:core/foundation_values.dart' show PublicId;
import 'package:ledger_accounts/model/category.dart';

import 'field_reads.dart';

/// What a category's row says it goes by: its id, its name and the names
/// it stands for ([Category.standsFor]).
typedef KeptNames = (String id, String name, List<String> standsFor);

/// The [KeptNames] of [json], a category's record as kept, as read before
/// any category is built; null for one with no id or name.
KeptNames? keptNames(Object? json) => switch (json) {
  {'id': final String id, 'name': final String name} => (
    id,
    name,
    switch (json['standsFor']) {
      final List<Object?> names => [...names.whereType<String>()],
      _ => const [],
    },
  ),
  _ => null,
};

/// Which category an id stands for. Records are kept under a category's id,
/// which never changes, and shown under its name, which can: so a category
/// renamed is one row written, not every entry that carries it.
///
/// A name no category has is that of the one standing for it, when one
/// does ([Category.standsFor]): what an app before the field booked under
/// 其他支出 while the book called its own otherwise. Any other (an entry
/// that still carries one since deleted) has no id and is kept as the
/// name it is.
final class CategoryRefs {
  CategoryRefs([Iterable<Category> categories = const []]) {
    categories.forEach(set);
  }

  final _names = <String, String>{};
  final _ids = <String, String>{};

  /// The id of the category standing for each name one does.
  final _standing = <String, String>{};

  /// The id of the category named [name], else of the one standing for
  /// it; null when there is neither. An id [nameOf] gave back in place of
  /// a name is that id still: a record
  /// written again while its category's row is set aside (a later
  /// version's) goes on naming it, and is under it once it can be read.
  String? idOf(String name) => _ids[name] ?? _standing[name] ?? _idIn(name);

  /// The id of the category named [name] itself, not of one standing for
  /// it: for what the person set on a name, a budget or what a category
  /// sits under.
  String? idNamed(String name) => _ids[name] ?? _idIn(name);

  /// [name] when it is an id, as [nameOf] gives one back.
  static String? _idIn(String name) => PublicId.isOne(name) ? name : null;

  /// The id of the category standing for [name], though another may be
  /// called so; null when none does.
  String? standingFor(String name) => _standing[name];

  /// The name what is kept under [name] shows under: that of the category
  /// standing for it while none has it, else [name] itself.
  String standing(String name) =>
      _ids.containsKey(name) ? name : _names[_standing[name]] ?? name;

  /// Whether any category stands for a name besides its own.
  bool get anyStanding => _standing.isNotEmpty;

  /// The name of the category with [id]; the id itself when there is none,
  /// so what cannot be placed is still shown.
  String nameOf(String id) => _names[id] ?? id;

  /// Puts [category] in, or renames the one with its id.
  void set(Category category) {
    final old = _names[category.id];
    if (old != null) _ids.remove(old);
    _names[category.id] = category.name;
    _ids[category.name] = category.id;
    _standing.removeWhere((_, id) => id == category.id);
    for (final name in category.standsFor) {
      _standing[name] = category.id;
    }
  }

  /// Starts again from what each category goes by, as read from the
  /// stored rows, before any category is built.
  void fill(Iterable<KeptNames> kept) {
    _names.clear();
    _ids.clear();
    _standing.clear();
    for (final (id, name, standsFor) in kept) {
      _names[id] = name;
      _ids[name] = id;
      for (final other in standsFor) {
        _standing[other] = id;
      }
    }
  }

  /// Takes the category with [id] out.
  void remove(String id) {
    final name = _names.remove(id);
    if (name != null) _ids.remove(name);
    _standing.removeWhere((_, of) => of == id);
  }
}

/// A category named [name] as it is kept under [key]: by its id, under
/// `${key}Id` (or [idKey]), when [idOf] knows it, else by the name.
Map<String, Object?> categoryRef(
  String key,
  String? name,
  String? Function(String name)? idOf, {
  String? idKey,
}) {
  if (name == null) return const {};
  final id = idOf?.call(name);
  return id == null ? {key: name} : {idKey ?? '${key}Id': id};
}

/// The name of the category [json] keeps under [key], by id or by name.
/// Up to 0.30.0 an id whose category was set aside was written back as the
/// name, so a name that is a category's id is that category.
String? categoryNameOf(
  Map<String, Object?> json,
  String key,
  CategoryRefs? refs, {
  String? idKey,
}) {
  final id = json[idKey ?? '${key}Id'];
  final kept = id is String ? id : wordsOrNone(json, key);
  return kept == null ? null : refs?.nameOf(kept) ?? kept;
}

/// The collections whose records name a category, as kept on disk.
const namingCollections = ['category', 'entry', 'budget', 'recurring', 'trash'];

/// [json], a record of [collection] as kept, with each category it names
/// by a name [idOf] knows named by that id instead; null when it names
/// none so. Every other field, known to this version or not, is kept.
///
/// A record names a category by name only while no category has that
/// name; once one has, the record names it by its id, so a rename is one
/// row written and reaches every record (see [CategoryRefs]).
Map<String, Object?>? namesToIds(
  String collection,
  Map<String, Object?> json,
  String? Function(String name) idOf,
) => switch (collection) {
  'entry' => _entryIds(json, idOf),
  'trash' => switch (json['entry']) {
    final Map<String, Object?> entry => switch (_entryIds(entry, idOf)) {
      null => null,
      final next => {...json, 'entry': next},
    },
    _ => null,
  },
  'category' => _byId(json, 'parent', 'parentId', idOf),
  'budget' || 'recurring' => _byId(json, 'category', 'categoryId', idOf),
  _ => null,
};

/// [json] with the category named under [key] named by its id under
/// [idKey]; null when none is named, it is by id already, or [idOf] does
/// not know the name.
Map<String, Object?>? _byId(
  Map<String, Object?> json,
  String key,
  String idKey,
  String? Function(String name) idOf,
) {
  final name = json[key];
  if (name is! String || json[idKey] != null) return null;
  final id = idOf(name);
  if (id == null) return null;
  return {...json, idKey: id}..remove(key);
}

/// An entry's category, its fee's and each part's, by id where [idOf]
/// knows them.
Map<String, Object?>? _entryIds(
  Map<String, Object?> json,
  String? Function(String name) idOf,
) {
  var next = _byId(json, 'category', 'categoryId', idOf);
  next = _byId(next ?? json, 'feeAs', 'feeAsId', idOf) ?? next;
  final parts = json['parts'];
  if (parts is! List<Object?>) return next;
  var moved = false;
  final named = <Object?>[];
  for (final part in parts) {
    final byId = part is Map<String, Object?>
        ? _byId(part, 'name', 'categoryId', idOf)
        : null;
    if (byId != null) moved = true;
    named.add(byId ?? part);
  }
  if (moved) next = {...next ?? json, 'parts': named};
  return next;
}
