import 'book_mapping.dart';
import 'old_shapes.dart';
import 'review.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_change_log.dart';
import '../repositories/entry_repository.dart';

/// The records in an old shape (`recordsNeedingReview`) and those on
/// 找不到的帳戶, kept change by change (review 112, R112-4): 更多 asks
/// them at every change, and mapping every entry of a book of 100,000
/// through [BookMapping] took 52–225 ms each time.
///
/// Worked out from every entry when first asked, and again only when the
/// accounts or the categories have changed since (what an entry's old
/// shapes rest on besides the entry itself), or the entries' changes were
/// not followed one by one ([reset]: the book read again, many entries
/// added at once, as the entries' own indexes are). Otherwise each
/// entry added or taken away since ([note]) is mapped alone, as it is
/// next asked: a save costs its own entries.
///
/// What [records] answers is what `recordsNeedingReview` answers over the
/// whole book, in the same order; [moved] the entries on 找不到的帳戶 in
/// the order written.
final class ReviewIndex implements EntryFollower {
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
  BookMapping? _mapping;

  /// Each entry with an old shape, or on 找不到的帳戶: what it has.
  final _flagged = Map<Entry, _Flags>.identity();

  /// The entries added or taken away since last asked, each beside
  /// whether it was added: in two lists, so noting one allocates nothing.
  final _changed = <Entry>[];
  final _added = <bool>[];

  /// How many times every entry was mapped.
  int get builds => _builds;
  var _builds = 0;

  @override
  void note(Entry e, {required bool added}) {
    if (_mapping == null) return;
    _changed.add(e);
    _added.add(added);
    // Following more changes than the book holds costs more than mapping
    // every entry once again.
    if (_changed.length > _entries.length + _slack) reset();
  }

  /// At least this many changes are followed, however small the book.
  static const _slack = 64;

  @override
  void reset() {
    _mapping = null;
    _accountsRead = null;
    _categoriesRead = null;
    _flagged.clear();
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
  /// comes or goes, or the holdings leave out others (review 116,
  /// R116-1: built and sorted again at every ask, it took 5 ms a save
  /// with 10,000 flagged, and 29–54 ms with 30,000).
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

  /// The entries paid from or into 找不到的帳戶, in the order written: the
  /// same list again until an entry flagged comes or goes.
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
  /// followed, or every entry mapped again when the accounts or the
  /// categories are no longer those they were mapped against. An entry
  /// that is not flagged, nor left out by the holdings, changes neither
  /// answer kept: its place in the order written does not move those of
  /// the others (only a change the entries do not follow renumbers them,
  /// which [reset]s).
  void _settle() {
    final accounts = _accounts.all;
    final categories = _categories.all;
    final mapping = _mapping;
    if (mapping == null ||
        !_same(accounts, _accountsRead!) ||
        !_same(categories, _categoriesRead!)) {
      return _build(accounts, categories);
    }
    for (var i = 0; i < _changed.length; i++) {
      final e = _changed[i];
      final flagged = _added[i] ? _add(mapping, e) : _remove(e);
      if (flagged) {
        _records = null;
        _moved = null;
      } else if (_outIds.contains(e.id)) {
        _records = null;
      }
    }
    _changed.clear();
    _added.clear();
  }

  void _build(List<Account> accounts, List<Category> categories) {
    reset();
    final mapping = BookMapping(accounts: accounts, categories: categories);
    // Exception to as-of-today: a record to put right is one whatever its
    // day.
    for (final e in _entries.all) {
      _add(mapping, e);
    }
    _accountsRead = accounts;
    _categoriesRead = categories;
    _mapping = mapping;
    _builds++;
  }

  /// Notes [e] added; whether it is flagged.
  bool _add(BookMapping mapping, Entry e) {
    final flags = _flagged[e];
    if (flags != null) {
      flags.held++;
      return true;
    }
    // Its place in the order is not read for its shapes.
    final shapes = mapping.map(e, 0).shapes;
    final moved = e.account == missingAccountId || e.to == missingAccountId;
    if (shapes.isEmpty && !moved) return false;
    _flagged[e] = _Flags(shapes, moved: moved);
    return true;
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
