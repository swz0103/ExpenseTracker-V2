import '../models/models.dart';
import 'arrival_order.dart';

/// What the screens and queries may ask of the categories.
abstract interface class CategoryReader {
  /// Every category, the placed ones first by place, then the others in
  /// the order they came; the list cannot be changed.
  List<Category> get all;

  /// The category named [name]; one with no id, shown in grey, when the
  /// book has none of that name (such as one since deleted).
  Category byName(String name);

  /// The categories offered for new entries of the kind: open ones.
  List<Category> forEntries({required bool income});

  /// Whether [name] can be a category's: not empty, not a name the book
  /// keeps for itself (all spending, transfers, a `#` tag budget) and not
  /// taken, in capitals or not, unless by [except].
  bool isNameFree(String name, {String? except});

  /// What the app books under [name], one of [bookedNames], goes under
  /// now: the category of that name, else the one standing for it
  /// ([Category.standsFor]), else [name] itself.
  String standing(String name);

  /// What the category named [name] is called when asked later, for an undo
  /// that puts back a record under it: its name then, or that of the one
  /// it was merged into since. [name] itself when none has it now, or none
  /// is left then.
  String Function() follow(String name);
}

/// The book's categories, in the order shown, with an index by name. The
/// commands that write use it; the screens see a [CategoryReader].
final class CategoryRepository implements CategoryReader {
  CategoryRepository([Iterable<Category> categories = const []]) {
    addAll(categories);
    _sort();
  }

  final _items = <Category>[];
  Map<String, Category>? _byName;
  Map<String, Category>? _byStanding;

  final _order = ArrivalOrder();

  /// The one each category taken away by a merge went into, by id.
  final _wentInto = <String, String>{};

  void _changed() => _byName = _byStanding = null;

  /// The placed ones first, by place, then the others in the order they
  /// came; those of one place in that order too.
  void _sort() {
    _items.sort((a, b) {
      final (pa, pb) = (a.place, b.place);
      if (pa != null && pb == null) return -1;
      if (pa == null && pb != null) return 1;
      if (pa != null && pb != null && pa != pb) return pa.compareTo(pb);
      return _order.compare(a.id, b.id);
    });
    _changed();
  }

  @override
  List<Category> get all => List.unmodifiable(_items);

  @override
  Category byName(String name) =>
      (_byName ??= {for (final c in _items) c.name: c})[name] ??
      Category.unknown(name);

  @override
  String standing(String name) =>
      byName(name).id.isNotEmpty ? name : standingFor(name)?.name ?? name;

  /// The category standing for [name], whether or not another is called so.
  Category? standingFor(String name) => (_byStanding ??= {
    for (final c in _items)
      for (final other in c.standsFor) other: c,
  })[name];

  @override
  List<Category> forEntries({required bool income}) => [
    for (final c in _items)
      if (c.income == income && !c.archived) c,
  ];

  @override
  bool isNameFree(String name, {String? except}) {
    final trimmed = name.trim();
    // A category keeps its own name, even one from before these rules.
    if (except != null && trimmed == except) return true;
    if (trimmed.isEmpty ||
        trimmed == allSpending ||
        trimmed == allInvesting ||
        trimmed == transferCategory ||
        trimmed.startsWith('#')) {
      return false;
    }
    // Told apart by more than their capitals: CoffeeT and coffeet are one
    // name to a person.
    final lower = trimmed.toLowerCase();
    return !_items.any(
      (c) => c.name != except && c.name.toLowerCase() == lower,
    );
  }

  @override
  String Function() follow(String name) {
    final id = byName(name).id;
    return () {
      String? at = id;
      // No longer than every merge known, should they go round.
      for (var i = 0; i <= _wentInto.length && at != null; i++) {
        for (final c in _items) {
          if (c.id == at) return c.name;
        }
        at = _wentInto[at];
      }
      return name;
    };
  }

  /// [category] under its name without the spaces around it, as every
  /// name is compared.
  static Category trimmed(Category category) {
    final name = category.name.trim();
    return name == category.name ? category : category.copyWith(name: name);
  }

  /// Adds [category] last; its name is checked by the caller.
  void add(Category category) => addAll([category]);

  /// Adds each of [categories] last, in order.
  void addAll(Iterable<Category> categories) {
    for (final c in categories) {
      _items.add(c);
      _order.came(c.id);
    }
    _changed();
  }

  /// Puts back [category], taken away by a change now undone, where it
  /// stood.
  void putBack(Category category) {
    _items.add(category);
    _order.back(category.id);
    _sort();
  }

  /// Gives the categories of [names] those places, in that order, as
  /// dragged on 分類, and returns those whose place changed; the others
  /// keep theirs after them.
  List<Category> place(List<String> names) {
    final moved = <Category>[];
    for (final (place, name) in names.indexed) {
      final index = _items.indexWhere((c) => c.name == name);
      if (index < 0 || _items[index].place == place) continue;
      _items[index] = _items[index].copyWith(place: place);
      moved.add(_items[index]);
    }
    if (moved.isNotEmpty) _sort();
    return moved;
  }

  /// Leaves the spending categories of [names], and no others, out of the
  /// whole budget; returns those changed.
  List<Category> leaveOutOfBudget(Set<String> names) {
    final changed = <Category>[];
    for (final (index, c) in _items.indexed) {
      final out = !c.income && names.contains(c.name);
      if (out == c.outsideBudget) continue;
      changed.add(_items[index] = c.copyWith(outsideBudget: out));
    }
    if (changed.isNotEmpty) _changed();
    return changed;
  }

  /// Puts [updated] in place of the category named [name], keeping its id,
  /// the names it stands for and, when [updated] has none, the place it was
  /// dragged to; returns what is kept, or null when there is no such
  /// category.
  Category? replace(String name, Category updated) {
    final index = _items.indexWhere((c) => c.name == name);
    if (index < 0) return null;
    final kept = _items[index];
    final next = updated.withId(kept.id).copyWith(standsFor: kept.standsFor);
    _items[index] = next.place == null
        ? next.copyWith(place: kept.place)
        : next;
    _changed();
    return _items[index];
  }

  /// Renames [from] to [to], the category and the parent of those under
  /// it. One called as the app books by itself ([bookedNames]) stands for
  /// that name from now on, and for its new one no more; returns the one
  /// that stood for it until now, if another did.
  List<Category> rename(String from, String to) {
    final renamed = byName(from);
    for (final (i, c) in _items.indexed) {
      if (c.name == from) _items[i] = c.copyWith(name: to);
      if (c.parent == from) _items[i] = _items[i].copyWith(parent: to);
    }
    _changed();
    unstand(renamed.id, [to]);
    final stood = stand(renamed.id, bookedOf(renamed));
    return [
      for (final c in stood)
        if (c.id != renamed.id) c,
    ];
  }

  /// The name of [category] when it is one the app books under by itself
  /// ([bookedNames]), on the same side; none otherwise.
  static List<String> bookedOf(Category category) => [
    if (bookedNames[category.name] == category.income) category.name,
  ];

  /// Has the category [id] stand for [names], and no other; returns each
  /// category that changes, its own included.
  List<Category> stand(String id, List<String> names) {
    final changed = <Category>[];
    if (names.isEmpty) return changed;
    for (final (i, c) in _items.indexed) {
      final stands = [
        for (final name in c.standsFor)
          if (!names.contains(name)) name,
        if (c.id == id)
          for (final name in names)
            if (name != c.name) name,
      ];
      if (stands.length == c.standsFor.length) continue;
      changed.add(_items[i] = c.copyWith(standsFor: stands));
    }
    if (changed.isNotEmpty) _changed();
    return changed;
  }

  /// Has the category [id] stand for none of [names]; returns it when it
  /// did for any.
  Category? unstand(String id, List<String> names) {
    final index = _items.indexWhere((c) => c.id == id);
    if (index < 0 || !_items[index].standsFor.any(names.contains)) return null;
    final c = _items[index];
    _changed();
    return _items[index] = c.copyWith(
      standsFor: [
        for (final name in c.standsFor)
          if (!names.contains(name)) name,
      ],
    );
  }

  /// Takes away [name], whose entries went elsewhere; those under it are
  /// no longer under anything. What it stood for, its own name too when the
  /// app books under it, [into] stands for from now on. Returns the one
  /// taken away, if any, those freed and those that stand for others now.
  ({Category? removed, List<Category> freed, List<Category> stood})
  removeMerged(String name, {String? into}) {
    final index = _items.indexWhere((c) => c.name == name);
    final removed = index < 0 ? null : _items.removeAt(index);
    var stood = const <Category>[];
    if (removed != null && into != null) {
      _changed();
      final target = _wentInto[removed.id] = byName(into).id;
      stood = stand(target, [...removed.standsFor, ...bookedOf(removed)]);
    }
    final freed = <Category>[];
    for (final (i, c) in _items.indexed) {
      if (c.parent == name) {
        freed.add(
          _items[i] = into == null
              ? c.copyWith(clearParent: true)
              : c.copyWith(parent: into),
        );
      }
    }
    _changed();
    return (removed: removed, freed: freed, stood: stood);
  }

  /// Puts [updated] in place of the category of its id.
  void update(Category updated) {
    final index = _items.indexWhere((c) => c.id == updated.id);
    if (index < 0) return;
    _items[index] = updated;
    _changed();
  }

  /// Takes the categories of [read], as when the book is read again.
  void replaceWith(CategoryRepository read) {
    final items = [...read._items];
    _items
      ..clear()
      ..addAll(items);
    _order.replaceWith(read._order);
    _changed();
  }
}
