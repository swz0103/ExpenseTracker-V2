import '../models/models.dart';

/// What the screens and queries may ask of the savings goals.
abstract interface class GoalReader {
  /// Every goal, in the order set; the list cannot be changed.
  List<Goal> get all;

  /// The goal [id]; null when the book has none.
  Goal? byId(String id);
}

/// The savings goals of the book. The commands that write use it; the
/// screens see a [GoalReader].
final class GoalRepository implements GoalReader {
  GoalRepository([Iterable<Goal> goals = const []]) : _items = [...goals];

  final List<Goal> _items;

  @override
  List<Goal> get all => List.unmodifiable(_items);

  @override
  Goal? byId(String id) => _items.where((g) => g.id == id).firstOrNull;

  /// Puts [goal] in place of the one of its id, where that stood; last
  /// for a new one.
  void put(Goal goal) {
    final at = _items.indexWhere((g) => g.id == goal.id);
    if (at < 0) {
      _items.add(goal);
    } else {
      _items[at] = goal;
    }
  }

  /// Puts [goal] back at [index] (or last, when the list is shorter now).
  void putAt(int index, Goal goal) =>
      _items.insert(index.clamp(0, _items.length), goal);

  /// Takes the goal [id] away; where it stood, null when there is none.
  int? remove(String id) {
    final at = _items.indexWhere((g) => g.id == id);
    if (at < 0) return null;
    _items.removeAt(at);
    return at;
  }

  /// Takes the goals of [goals], as when the book is read again.
  void replaceWith(Iterable<Goal> goals) {
    final copy = [...goals];
    _items
      ..clear()
      ..addAll(copy);
  }
}
