import '../models/models.dart';
import 'entry_reader.dart' show EntryChange, EntryReader;

/// The changes to a book's entries, followed one by one: how many each
/// account's entries had, with the latest of them, and which stocks'
/// entries changed when. What `EntryRepository.changesOf` and
/// `holdingsChangedSince` answer from (review 93, R93-1, R93-2), so a
/// running balance or a stock's holdings follow a save rather than being
/// worked out again from every entry.
final class EntryChangeLog {
  /// Told of every entry added or taken away, one by one, and when the
  /// changes are no longer followed one by one ([forget]: many entries
  /// added at once, the entries put in place whole): what keeps an index
  /// of its own of the entries (the records 待檢查紀錄 lists, review 112,
  /// R112-4) follows each change rather than reading the whole book.
  EntryFollower? follower;

  /// Each account's changes: how many, and the latest of them.
  final _logs = <String, _AccountLog>{};

  /// How many changes of an account [since] can at least follow.
  static const _kept = 64;

  /// Changes to the entries naming a stock, counted.
  var _stockCount = 0;

  /// The count of [_stockCount] each stock's entries last changed at.
  final _stockChanged = <String, int>{};

  /// Notes that [e] was [added] or taken away: on the account it is paid
  /// from and the one it goes to, each once. Nothing allocated per
  /// change but the room its lists grow by, so a batch of 20,000 (a
  /// merchant renamed) costs about what counting them did
  /// (`batch_write_gate`).
  void note(Entry e, {required bool added}) {
    follower?.note(e, added: added);
    if (e.holding case final code?) _stockChanged[code] = ++_stockCount;
    (_logs[e.account] ??= _AccountLog()).note(e, added);
    final to = e.to;
    if (to != null && to != e.account) {
      (_logs[to] ??= _AccountLog()).note(e, added);
    }
  }

  /// How many changes [account]'s entries had.
  int countOf(String account) => _logs[account]?.count ?? 0;

  /// How many changes the entries naming a stock had.
  int get stockCount => _stockCount;

  /// The changes of [account] after its [countOf] was [from], in order;
  /// null when they are no longer all kept.
  List<EntryChange>? since(String account, int from) {
    final log = _logs[account];
    final now = log?.count ?? 0;
    if (from == now) return const [];
    if (log == null || from > now || log.forgotten || log.first > from + 1) {
      return null;
    }
    return [
      for (var i = from + 1 - log.first; i < log.entries.length; i++)
        (entry: log.entries[i], added: log.added[i]),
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
  void forget() {
    follower?.reset();
    for (final log in _logs.values) {
      log.forget();
    }
  }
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

/// One account's changes: how many it had ([count]), and the latest of
/// them, each entry beside whether it was added, the first of them the
/// [first]th change. Kept in two lists, not a record a change, so noting
/// one allocates nothing.
final class _AccountLog {
  var count = 0;
  var first = 1;
  final entries = <Entry>[];
  final added = <bool>[];

  /// Whether the changes kept were let go since the last noted.
  var forgotten = false;

  void note(Entry e, bool isAdded) {
    count++;
    if (forgotten) {
      forgotten = false;
      entries.clear();
      added.clear();
      first = count;
    }
    entries.add(e);
    added.add(isAdded);
    if (entries.length >= 2 * EntryChangeLog._kept) {
      final drop = entries.length - EntryChangeLog._kept;
      entries.removeRange(0, drop);
      added.removeRange(0, drop);
      first += drop;
    }
  }

  void forget() => forgotten = true;
}

/// What follows the entries change by change ([EntryChangeLog.follower]).
abstract interface class EntryFollower {
  /// [e], this very entry, was [added] to the entries or taken away.
  void note(Entry e, {required bool added});

  /// The changes are no longer followed one by one: nothing noted before
  /// holds, and the entries are to be read whole again.
  void reset();
}
