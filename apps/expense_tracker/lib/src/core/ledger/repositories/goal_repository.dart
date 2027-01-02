import '../models/models.dart';
import 'arrival_order.dart';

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
  GoalRepository([Iterable<Goal> goals = const []])
    : _items = [...goals],
      _order = ArrivalOrder(goals.map((g) => g.id));

  final List<Goal> _items;
  final ArrivalOrder _order;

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
      _order.came(goal.id);
    } else {
      _items[at] = goal;
    }
  }

  /// Puts back [goal], taken away before, where it stood; false, changing
  /// nothing, when the book holds its id again.
  bool putBack(Goal goal) {
    if (byId(goal.id) != null) return false;
    _order.back(goal.id);
    _items
      ..add(goal)
      ..sort((a, b) => _order.compare(a.id, b.id));
    return true;
  }

  /// Takes the goal [id] away and returns it; null when there is none.
  Goal? remove(String id) {
    final at = _items.indexWhere((g) => g.id == id);
    return at < 0 ? null : _items.removeAt(at);
  }

  /// Takes the goals of [read], as when the book is read again.
  void replaceWith(GoalRepository read) {
    final items = [...read._items];
    _items
      ..clear()
      ..addAll(items);
    _order.replaceWith(read._order);
  }
}
