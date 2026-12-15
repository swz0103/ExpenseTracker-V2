import 'package:core/constants/retention.dart';
import 'package:expense_tracker/src/core/ledger/persistence/trash_clock_kept.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';

/// A phone, the app on it and a book with its trash, in made-up real
/// time, for the trash's count of time (COR-03, review 137): the real
/// [TrashClock], kept and read back as the book keeps it
/// ([trashClockMeta], [trashClockOf]), under the rules the book's data
/// source keeps (`SqlLedgerDataSource`): one count while the book is open,
/// read again or not; an entry kept only with the count it was stamped by,
/// or later, in the same write. What may happen: time passing, asleep or
/// not; the phone's clock set anywhere, its zone changed; the phone
/// started again, its uptime told or not; the app started again,
/// unlocked, returned to; an entry deleted; a write refused, and the book
/// read back; a backup restored; the book made again from its records.
///
/// Its oracle knows the real time each entry was deleted (or came into
/// the book, restored), and how many starts ([starts]: of the phone, or
/// of the app where the phone does not tell its uptime) there were since,
/// and nothing of how the trash counts. Each entry let go is checked
/// against the invariant: never before [trashRetention] passed for real,
/// less [TrashClock.startAllowance] for each start since ([early]).
final class TrashWorld {
  TrashWorld({bool legacy = false}) {
    if (legacy) {
      // A book from a version before the count: entries with no stamp,
      // the keys it kept then, none of the count's.
      meta['trashSeen'] = 20000;
      for (final id in ['old1', 'old2']) {
        disk[id] = null;
        _truth[id] = (at: real, starts: starts);
      }
    }
  }

  /// Real time since the world began.
  var real = Duration.zero;

  /// How far the phone's clock is from the real time.
  var offset = Duration.zero;

  /// The phone's start (BOOT_COUNT), and when it began.
  var boot = 1;
  var bootAt = Duration.zero;

  /// Whether this start of the phone tells its uptime.
  var uptimeTold = true;

  /// The app's run, and its stopwatch (which misses sleep).
  var run = 0;
  var runAwake = Duration.zero;
  var _process = false;

  /// Whether the app's process runs.
  bool get running => _process;

  /// The uptime last read (`AppUptime`) and the time awake since.
  var _readUp = Duration.zero;
  var _awakeSinceRead = Duration.zero;

  /// Starts that may each count [TrashClock.startAllowance] more than
  /// passed: of the phone, and of the app where the phone does not tell
  /// its uptime.
  var starts = 0;

  /// What the book keeps: its meta, and the trash by entry id with its
  /// stamp.
  final meta = <String, int>{};
  final disk = <String, TrashStamp?>{};

  /// What the open app holds.
  TrashClock? clock;
  final memory = <String, TrashStamp?>{};

  /// How many writes from now on are refused.
  var refuse = 0;

  /// Each entry deleted and not let go: when, for real, and [starts] then.
  final _truth = <String, ({Duration at, int starts})>{};

  /// Entries let go before their time ([early]), told.
  final early = <String>[];

  /// Each entry let go: how long it lived for real, and starts since.
  final letGo = <String, ({Duration lived, int starts})>{};

  var _ids = 0;

  /// Each look the trash took: when, for real, in which start (of the
  /// phone, `boot-…`, or of the app where the phone does not tell its
  /// uptime, `run-…`), and how long that start had run for real.
  final looks = <({Duration real, String start, Duration up})>[];

  /// The look each entry was stamped at, and the look it was let go at.
  final stampLook = <String, int>{};
  final goneLook = <String, int>{};

  /// The looks that may let go (the book opened, the app returned to).
  final lettingLooks = <int>{};

  /// The phone's clock now.
  DateTime get wall => DateTime.utc(2026).add(real + offset);

  /// Time passes, [asleep] of it with the phone asleep.
  void wait(Duration d, {Duration asleep = Duration.zero}) {
    real += d;
    final awake = d - (asleep > d ? d : asleep);
    _awakeSinceRead += awake;
    runAwake += awake;
  }

  /// The phone starts again, the app's process with it. [told]: whether
  /// this start tells its uptime; when it does not, the start of the
  /// app's next process is counted instead.
  void reboot({bool told = true}) {
    boot++;
    bootAt = real;
    uptimeTold = told;
    if (told) starts++;
    _readUp = Duration.zero;
    _awakeSinceRead = Duration.zero;
    kill();
  }

  /// The app's process ends (swiped away, killed in the background).
  void kill() {
    if (!_process) return;
    _process = false;
    clock = null;
    memory.clear();
    run++;
  }

  /// The uptime as `AppUptime` tells it: read again ([read]) as the book
  /// opens and the app comes back; between, a stopwatch since.
  TrashLook _look({bool read = false}) {
    looks.add((
      real: real,
      start: uptimeTold ? 'boot-$boot' : 'run-$run',
      up: real - bootAt,
    ));
    if (read && uptimeTold) {
      _readUp = real - bootAt;
      _awakeSinceRead = Duration.zero;
    }
    return uptimeTold
        ? (
            wall: wall,
            boot: bootNumber('boot-$boot'),
            up: _readUp + _awakeSinceRead,
            told: true,
          )
        : (wall: wall, boot: bootNumber('run-$run'), up: runAwake, told: false);
  }

  var _read = false;

  bool _write(void Function() then) {
    if (refuse > 0) {
      refuse--;
      return false;
    }
    then();
    return true;
  }

  void _keep(TrashClock c) => _write(() => meta.addAll(trashClockMeta(c)));

  /// The book opened (the app started, or unlocked, or read again after a
  /// refused write): `keptTrashClock` and `decodeBook`.
  void open() {
    if (!_process) {
      // A new process: its own run, and stopwatch.
      _process = true;
      runAwake = Duration.zero;
      if (!uptimeTold) starts++;
    }
    final going = clock;
    _read = true;
    final kept = going != null && going.id == meta[trashClockKey]
        ? going
        : trashClockOf(
            (key) => meta[key],
            look: () => _look(read: _read),
            keep: _keep,
          );
    clock = kept;
    kept.observe();
    lettingLooks.add(looks.length - 1);
    _read = false;
    memory.clear();
    final cut = kept.cut;
    for (final MapEntry<String, TrashStamp?>(:key, :value) in [
      ...disk.entries,
    ]) {
      if (TrashClock.goneAt(cut, value)) {
        _gone(key);
        _write(() => disk.remove(key));
      } else if (value?.clock != cut.clock) {
        // Stamped anew as the book opens (`decodeBook`, review 139 LOW-4).
        final fresh = (clock: cut.clock, at: cut.elapsed);
        memory[key] = fresh;
        _write(() => disk[key] = fresh);
      } else {
        memory[key] = value;
      }
    }
  }

  /// The app returned to: the uptime read, the trash looks and lets go
  /// (`Ledger.checkDay`).
  void back() {
    final c = clock;
    if (c == null) return open();
    _read = true;
    c.observe();
    _read = false;
    lettingLooks.add(looks.length - 1);
    for (final MapEntry<String, TrashStamp?>(:key, :value) in [
      ...memory.entries,
    ]) {
      if (c.letsGo(value)) {
        memory.remove(key);
        _gone(key);
        _write(() => disk.remove(key));
      }
    }
  }

  /// An entry deleted; its id. Refused, the book is read back.
  String delete() {
    if (clock == null) open();
    final c = clock!;
    final id = 'e${_ids++}';
    final stamp = c.stamp();
    stampLook[id] = looks.length - 1;
    memory[id] = stamp;
    _truth[id] = (at: real, starts: starts);
    final kept = _write(() {
      disk[id] = stamp;
      meta.addAll(trashClockMeta(c));
    });
    if (!kept) {
      _truth.remove(id);
      open();
    }
    return id;
  }

  /// A backup restored over the book: its trash, not its count; the app
  /// opens it as a new book, in the same run.
  void restore() {
    meta.clear();
    clock = null;
    for (final id in disk.keys) {
      _truth[id] = (at: real, starts: starts);
    }
    open();
  }

  /// The book made again from its records, or sealed with new keys: its
  /// count goes on with it; the app opens it afresh.
  void salvage() {
    clock = null;
    open();
  }

  /// Whether the trash still holds [id].
  bool keeps(String id) => memory.containsKey(id) || disk.containsKey(id);

  void _gone(String id) {
    final truth = _truth.remove(id);
    if (truth == null) return;
    goneLook[id] = looks.length - 1;
    final lived = real - truth.at;
    final since = starts - truth.starts;
    letGo[id] = (lived: lived, starts: since);
    if (lived + TrashClock.startAllowance * since < trashRetention) {
      early.add(
        '$id let go ${lived.inHours}h after deletion, $since starts since',
      );
    }
  }
}
