import '../models/models.dart';
import 'entry_reader.dart' show EntryChange;

/// The changes to a book's entries, followed one by one: how many each
/// account's entries had, with the latest of them, and which stocks'
/// entries changed when. What `EntryRepository.changesOf` and
/// `holdingsChangedSince` answer from (review 93, R93-1, R93-2), so a
/// running balance or a stock's holdings follow a save rather than being
/// worked out again from every entry.
final class EntryChangeLog {
  /// Changes to the entries of each account, counted.
  final _counts = <String, int>{};

  /// The latest changes to the entries of each account, each with the
  /// count of [_counts] it made: at least [_kept] of them.
  final _logs = <String, List<(int, EntryChange)>>{};

  /// How many changes of an account [since] can at least follow.
  static const _kept = 64;

  /// Changes to the entries naming a stock, counted.
  var _stockCount = 0;

  /// The count of [_stockCount] each stock's entries last changed at.
  final _stockChanged = <String, int>{};

  /// Notes that [e], of [accounts] (each once), was [added] or taken
  /// away.
  void note(Entry e, Iterable<String> accounts, {required bool added}) {
    if (e.holding case final code?) _stockChanged[code] = ++_stockCount;
    for (final account in accounts) {
      final count = (_counts[account] ?? 0) + 1;
      _counts[account] = count;
      final log = _logs[account] ??= [];
      log.add((count, (entry: e, added: added)));
      if (log.length >= 2 * _kept) log.removeRange(0, log.length - _kept);
    }
  }

  /// How many changes [account]'s entries had.
  int countOf(String account) => _counts[account] ?? 0;

  /// How many changes the entries naming a stock had.
  int get stockCount => _stockCount;

  /// The changes of [account] after its [countOf] was [from], in order;
  /// null when they are no longer all kept.
  List<EntryChange>? since(String account, int from) {
    final now = countOf(account);
    if (from == now) return const [];
    final log = _logs[account];
    if (from > now || log == null || log.first.$1 > from + 1) return null;
    return [
      for (final (count, change) in log)
        if (count > from) change,
    ];
  }

  /// The stocks whose entries changed after [stockCount] was [from].
  Set<String> stocksSince(int from) => from == _stockCount
      ? const {}
      : {
          for (final MapEntry(:key, :value) in _stockChanged.entries)
            if (value > from) key,
        };

  /// Lets the changes kept go: a change not followed one by one makes
  /// them of no use.
  void forget() => _logs.clear();
}
