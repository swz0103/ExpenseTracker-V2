import 'loose_categories.dart';
import 'old_shapes.dart';
import 'review.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_change_log.dart';
import '../repositories/entry_repository.dart';

/// What the entries keep of accounts and categories the book may not
/// have, whatever their day.
abstract interface class ReviewReader {
  /// The entries paid from or into 找不到的帳戶, where the book step moved
  /// them, in the order written: the same list again until an entry
  /// flagged comes or goes.
  List<Entry> get moved;

  /// How many entries are under each category's name
  /// (`looseCategoriesOf`).
  NamesUsed get namesUsed;
}

/// The records in an old shape (`recordsNeedingReview`) and those on
/// 找不到的帳戶, kept change by change: 更多 asks
/// them at every change, and reading every entry of a book of 100,000
/// for its shapes took 52–225 ms each time.
///
/// Worked out from every entry when first asked, or ahead of that between
/// frames once the book is on the screen ([prepare]); again whole only
/// when the entries' changes were not followed one by one ([reset]: the
/// book read again, many entries added at once, as the entries' own
/// indexes are). Otherwise each entry added or taken away since ([note])
/// is read alone, as it is next asked: a save costs its own entries.
///
/// What an entry's old shapes rest on besides the entry itself is an
/// account's kind and currency, and which side each category name is on
/// ([OldShapes]). An account or a category changed in anything else (a
/// name, a colour, archived) reads nothing again; one changed in those
/// reads again only the entries that name it (before,
/// any change to an account or a category read the whole book again).
///
/// What [records] answers is what `recordsNeedingReview` answers over the
/// whole book, in the same order; [moved] the entries on 找不到的帳戶 in
/// the order written.
final class ReviewIndex implements EntryFollower, ReviewReader {
  ReviewIndex({
    required this._entries,
    required this._accounts,
    required this._categories,
    required this._leftOut,
  });

  final EntryReader _entries;
  final AccountReader _accounts;
  final CategoryReader _categories;

  /// The trades the holdings leave out, by id (`HoldingRepository`).
  final List<String> Function() _leftOut;

  /// The accounts and categories the entries kept were mapped against;
  /// null until first asked, and once let go.
  List<Account>? _accountsRead;
  List<Category>? _categoriesRead;
  OldShapes? _reader;

  /// Each entry with an old shape, or on 找不到的帳戶: what it has.
  final _flagged = Map<Entry, _Flags>.identity();

  /// The entries added or taken away since last asked, each beside
  /// whether it was added: in two lists, so noting one allocates nothing.
  final _changed = <Entry>[];
  final _added = <bool>[];

  /// How many times every entry was mapped.
  int get builds => _builds;
  var _builds = 0;

  /// Bumped by every change to the entries: a [prepare] under way stops
  /// when it moves.
  var _heard = 0;

  @override
  void note(Entry e, {required bool added}) {
    _heard++;
    if (_reader == null) return;
    _changed.add(e);
    _added.add(added);
    // Following more changes than the book holds costs more than reading
    // every entry once again.
    if (_changed.length > _entries.length + _slack) reset();
  }

  /// At least this many changes are followed, however small the book.
  static const _slack = 64;

  @override
  void reset() {
    _heard++;
    _reader = null;
    _accountsRead = null;
    _categoriesRead = null;
    _flagged.clear();
    _used = NamesUsed();
    _changed.clear();
    _added.clear();
    _records = null;
    _moved = null;
    _outRead = const [];
    _outIds = const {};
  }

  /// Every record of an old shape, in the order kept, each reason once,
  /// as `recordsNeedingReview` reads them off the whole book: the same
  /// list again until an entry flagged, or one the holdings leave out,
  /// comes or goes, or the holdings leave out others (built and sorted again at
  /// every ask, it took 5 ms a save with 10,000 flagged, and 29–54 ms with
  /// 30,000).
  List<NeedsReview> get records {
    _settle();
    final out = _leftOut();
    final kept = _records;
    if (kept != null && _sameIds(out, _outRead)) return kept;
    final outIds = out.toSet();
    final some = Set<Entry>.identity();
    for (final MapEntry(:key, :value) in _flagged.entries) {
      if (value.shapes.isNotEmpty) some.add(key);
    }
    for (final id in out) {
      if (_entries.byId(id) case final e?) some.add(e);
    }
    _outRead = List.of(out);
    _outIds = outIds;
    return _records = List.unmodifiable([
      for (final e in _entries.written(some)) ...[
        for (final shape in _flagged[e]?.shapes ?? const <OldShape>{})
          reviewOf(shape, e.id),
        if (outIds.contains(e.id)) Oversold(e.id),
      ],
    ]);
  }

  @override
  NamesUsed get namesUsed {
    _settle();
    return _used;
  }

  /// Counted as the entries are mapped; no account or category changes it.
  var _used = NamesUsed();

  @override
  List<Entry> get moved {
    _settle();
    return _moved ??= List.unmodifiable(
      _entries.written([
        for (final MapEntry(:key, :value) in _flagged.entries)
          if (value.moved) key,
      ]),
    );
  }

  /// What [records] and [moved] last answered; null once an entry they
  /// rest on has come or gone since.
  List<NeedsReview>? _records;
  List<Entry>? _moved;

  /// The trades left out [_records] was worked out with, as given and by
  /// id.
  List<String> _outRead = const [];
  Set<String> _outIds = const {};

  /// Brings what is kept up to the entries as they are: each change
  /// followed, then the entries naming an account or a category whose
  /// change can change their shapes mapped again. An entry that is not
  /// flagged, nor left out by the holdings, changes neither answer kept:
  /// its place in the order written does not move those of the others
  /// (only a change the entries do not follow renumbers them, which
  /// [reset]s).
  void _settle() {
    final accounts = _accounts.all;
    final categories = _categories.all;
    final reader = _reader;
    if (reader == null) return _build(accounts, categories);
    for (var i = 0; i < _changed.length; i++) {
      final e = _changed[i];
      final flagged = _added[i] ? _add(reader, e) : _remove(e);
      _used.count(e, _added[i] ? 1 : -1);
      if (flagged) {
        _records = null;
        _moved = null;
      } else if (_outIds.contains(e.id)) {
        _records = null;
      }
    }
    _changed.clear();
    _added.clear();
    if (!_same(accounts, _accountsRead!) ||
        !_same(categories, _categoriesRead!)) {
      _follow(accounts, categories);
    }
  }

  /// Maps again the entries [accounts] and [categories] can map otherwise
  /// than those read before: those naming an account whose kind or
  /// currency changed, or that came or went; and those naming a category
  /// name that came to a side or left it.
  void _follow(List<Account> accounts, List<Category> categories) {
    final reader = OldShapes(accounts: accounts, categories: categories);
    final ids = _accountsMoved(_accountsRead!, accounts);
    final names = _namesMoved(_categoriesRead!, categories);
    _reader = reader;
    _accountsRead = accounts;
    _categoriesRead = categories;
    final again = Set<Entry>.identity();
    for (final id in ids) {
      // Exception to as-of-today: a record to put right is one whatever
      // its day.
      again.addAll(_entries.ofAccount(id));
    }
    if (names.isNotEmpty) {
      // Exception to as-of-today: a record to put right is one whatever
      // its day.
      for (final e in _entries.all) {
        if (_names(e, names)) again.add(e);
      }
    }
    var changed = false;
    for (final e in again) {
      if (_remap(reader, e)) changed = true;
    }
    if (changed) {
      _records = null;
      _moved = null;
    }
  }

  /// The accounts of [before] and [now] whose kind or currency differ, or
  /// that one of them does not hold.
  static Set<String> _accountsMoved(List<Account> before, List<Account> now) {
    (AccountKind, String) shape(Account a) => (a.kind, a.currency);
    final was = {for (final a in before) a.id: shape(a)};
    final after = {for (final a in now) a.id: shape(a)};
    return {
      for (final id in {...was.keys, ...after.keys})
        if (was[id] != after[id]) id,
    };
  }

  /// The category names on a side in one of [before] and [now] and not
  /// the other.
  static Set<String> _namesMoved(List<Category> before, List<Category> now) {
    Set<(String, bool)> sides(List<Category> all) => {
      for (final c in all) (c.name, c.income),
    };
    final was = sides(before);
    final after = sides(now);
    return {
      for (final (name, _) in [
        ...was.difference(after),
        ...after.difference(was),
      ])
        name,
    };
  }

  /// Whether [e] is mapped by any category name of [names]: its own, a
  /// part's, its fee's.
  static bool _names(Entry e, Set<String> names) {
    if (names.contains(e.category)) return true;
    for (final (name, _) in e.parts) {
      if (names.contains(name)) return true;
    }
    return e.fee > 0 && names.contains(e.feeAs ?? feeCategory);
  }

  /// Reads [e], held, again with [reader]; whether what it has changed.
  bool _remap(OldShapes reader, Entry e) {
    final had = _flagged[e];
    final now = _flagsOf(reader, e);
    if (now == null) {
      if (had == null) return false;
      _flagged.remove(e);
      return true;
    }
    if (had != null &&
        had.moved == now.moved &&
        had.shapes.length == now.shapes.length &&
        had.shapes.containsAll(now.shapes)) {
      return false;
    }
    _flagged[e] = now..held = had?.held ?? 1;
    return true;
  }

  /// Maps every entry ahead of the first ask, [_slice] entries a step,
  /// [goOn] awaited before each (the app runs each between frames once
  /// the book is on the screen): 更多 opened then reads what is kept
  /// (about 380 ms on the host at 100,000 entries when
  /// first opened). Stops once [goOn] answers false, the entries change
  /// or they are asked for meanwhile: the first ask maps them then.
  Future<void> prepare(Future<bool> Function() goOn) async {
    if (_reader != null) return;
    final heard = _heard;
    final accounts = _accounts.all;
    final categories = _categories.all;
    final reader = OldShapes(accounts: accounts, categories: categories);
    // Exception to as-of-today: a record to put right is one whatever its
    // day.
    final all = _entries.all;
    final found = Map<Entry, _Flags>.identity();
    final used = NamesUsed();
    for (var from = 0; from < all.length; from += _slice) {
      if (!await goOn() || _reader != null || _heard != heard) return;
      for (var i = from; i < all.length && i < from + _slice; i++) {
        _addTo(found, reader, all[i]);
        used.count(all[i], 1);
      }
    }
    if (_reader != null || _heard != heard) return;
    reset();
    _flagged.addAll(found);
    _used = used;
    _accountsRead = accounts;
    _categoriesRead = categories;
    _reader = reader;
    _builds++;
  }

  /// How many entries [prepare] maps a step: a few milliseconds' work.
  static const _slice = 2000;

  void _build(List<Account> accounts, List<Category> categories) {
    reset();
    final reader = OldShapes(accounts: accounts, categories: categories);
    // Exception to as-of-today: a record to put right is one whatever its
    // day.
    for (final e in _entries.all) {
      _add(reader, e);
      _used.count(e, 1);
    }
    _accountsRead = accounts;
    _categoriesRead = categories;
    _reader = reader;
    _builds++;
  }

  /// Notes [e] added; whether it is flagged.
  bool _add(OldShapes reader, Entry e) => _addTo(_flagged, reader, e);

  /// Notes [e] added to [flagged]; whether it is flagged.
  static bool _addTo(Map<Entry, _Flags> flagged, OldShapes reader, Entry e) {
    final flags = flagged[e];
    if (flags != null) {
      flags.held++;
      return true;
    }
    final now = _flagsOf(reader, e);
    if (now == null) return false;
    flagged[e] = now;
    return true;
  }

  /// What [e] has as [reader] reads it; null when it is not flagged.
  static _Flags? _flagsOf(OldShapes reader, Entry e) {
    // No record of the book, and no old version wrote one.
    if (e.isPast) return null;
    final shapes = reader.of(e);
    final moved = e.account == missingAccountId || e.to == missingAccountId;
    if (shapes.isEmpty && !moved) return null;
    return _Flags(shapes, moved: moved);
  }

  /// Notes [e] taken away; whether it was flagged.
  bool _remove(Entry e) {
    final flags = _flagged[e];
    if (flags == null) return false;
    if (--flags.held == 0) _flagged.remove(e);
    return true;
  }

  /// Whether [now] names the very trades [then] named, in that order.
  static bool _sameIds(List<String> now, List<String> then) {
    if (identical(now, then)) return true;
    if (now.length != then.length) return false;
    for (var i = 0; i < now.length; i++) {
      if (now[i] != then[i]) return false;
    }
    return true;
  }

  /// Whether [now] holds the very records [then] held, in that order.
  static bool _same<T>(List<T> now, List<T> then) {
    if (now.length != then.length) return false;
    for (var i = 0; i < now.length; i++) {
      if (!identical(now[i], then[i])) return false;
    }
    return true;
  }
}

/// What an entry flagged has: its old shapes, whether it is on
/// 找不到的帳戶, and how many times the entries hold it.
final class _Flags {
  _Flags(this.shapes, {required this.moved});

  final Set<OldShape> shapes;
  final bool moved;
  var held = 1;
}
