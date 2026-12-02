import '../models/models.dart';
import 'entry_reader.dart' show EntryChange, EntryReader;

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

  /// [account]'s version in [generation] ([EntryReader.versionOf]).
  int versionOf(String account, int generation) =>
      EntryVersion.pack(generation, countOf(account));

  /// [account]'s changes since its version [since], while that is of
  /// [generation] ([EntryReader.changesOf]).
  List<EntryChange>? changesOf(String account, int since, int generation) =>
      EntryVersion.generationOf(since) == generation
      ? this.since(account, EntryVersion.countOf(since))
      : null;

  /// The stocks' version in [generation] ([EntryReader.holdingsVersion]).
  int holdingsVersion(int generation) =>
      EntryVersion.pack(generation, _stockCount);

  /// The stocks changed since their version [since], while that is of
  /// [generation] ([EntryReader.holdingsChangedSince]).
  Set<String>? holdingsChangedSince(int since, int generation) =>
      EntryVersion.generationOf(since) == generation
      ? stocksSince(EntryVersion.countOf(since))
      : null;

  /// Lets the changes kept go: a change not followed one by one makes
  /// them of no use.
  void forget() => _logs.clear();
}

/// A version of the entries ([EntryReader.versionOf],
/// [EntryReader.holdingsVersion]) as one number: the generation, bumped
/// by a change not followed one by one, and the count of changes
/// followed within it. Packed by multiplying, never by a bit shift: on
/// the web (dart2js) `<<` and `|` work in 32 bits, so `generation << 32`
/// was 0 and a batch import left a balance as it was (review 102,
/// R102-1). Exact while below 2^53, on the VM and the web alike: up to
/// [counts] changes in a generation and 2^21 generations.
abstract final class EntryVersion {
  /// How many counts one generation spans: 2^32.
  static const counts = 4294967296;

  /// The most generations a version stays exact for on the web.
  static const generations = 2097152;

  /// [generation] and [count] as one version.
  static int pack(int generation, int count) {
    assert(count >= 0 && count < counts, 'count $count');
    assert(
      generation >= 0 && generation < generations,
      'generation $generation',
    );
    return generation * counts + count;
  }

  /// The generation of [version], as [pack] took it.
  static int generationOf(int version) => version ~/ counts;

  /// The count of [version], as [pack] took it.
  static int countOf(int version) => version % counts;
}
