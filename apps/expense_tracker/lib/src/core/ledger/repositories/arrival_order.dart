/// Where each record of a kind stands in the order they came, by id, as
/// the file keeps its rows: one taken away keeps its place, so an undo
/// puts it back where the next start reads it, whatever else came, went
/// or was put back in between.
final class ArrivalOrder {
  ArrivalOrder([Iterable<String> ids = const []]) {
    ids.forEach(came);
  }

  final _at = <String, int>{};
  var _next = 0;

  /// Notes that [id] came, after every other.
  void came(String id) => _at[id] = _next++;

  /// Notes that [id] is back, where it stood; last when it never came.
  void back(String id) => _at[id] ??= _next++;

  int compare(String a, String b) => _at[a]!.compareTo(_at[b]!);

  /// Takes the order of [read], as when the book is read again. One taken
  /// away before, which [read] does not have, still stands after the one
  /// it came after.
  void replaceWith(ArrivalOrder read) {
    final ids = read._ids;
    final had = _ids;
    for (final (i, id) in had.indexed) {
      if (read._at.containsKey(id)) continue;
      ids.insert(i == 0 ? 0 : ids.indexOf(had[i - 1]) + 1, id);
    }
    _at.clear();
    _next = 0;
    ids.forEach(came);
  }

  List<String> get _ids => _at.keys.toList()..sort(compare);
}
