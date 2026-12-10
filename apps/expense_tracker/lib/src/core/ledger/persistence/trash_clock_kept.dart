import 'dart:async' show FutureOr, unawaited;
import 'dart:math' show Random;

import 'package:core/time/clock.dart';
import 'package:storage/storage.dart' show EncryptedDatabase, RowWriter;

import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';
import '../trash_clock.dart';

/// Where the book keeps its [TrashClock] beside the records: the latest
/// day the trash believed, and the last different days the clock said
/// ([TrashClock.saw]: how many, then each), as days since 1970-01-01 (a
/// day held as a UTC midnight), -1 for none. Not carried by a backup: a
/// book restored starts afresh, letting nothing go before it believes a
/// day; a book made again from its records (`LedgerVault.salvage`) or
/// sealed with new keys keeps them ([trashClockKeys]). A version before
/// WP4-B3 kept a day far on and a count of days instead (`trashAhead`,
/// `trashAheadDays`): no longer read, the days said start afresh.
const trashSeenKey = 'trashSeen';
const trashSawKey = 'trashSaw';

/// The day of [TrashClock.liftFrom], or -1 when there is none.
const trashLiftKey = 'trashLift';

/// The day of [TrashClock.liftTo], or -1 when there is none.
const trashLiftToKey = 'trashLiftTo';

/// The [TrashClock.mark] (review 134 #1): its day (-1 when there is
/// none), the start of the phone it was made in ([bootNumber]) and the
/// uptime then, in milliseconds.
const trashMarkKey = 'trashMark';
const trashMarkBootKey = 'trashMarkBoot';
const trashMarkAtKey = 'trashMarkAt';

/// The [TrashClock.carry] (review 134 #2), as the mark is kept.
const trashCarryKey = 'trashCarry';
const trashCarryBootKey = 'trashCarryBoot';
const trashCarryAtKey = 'trashCarryAt';

/// The key of the [i]th day of [TrashClock.saw].
String trashSawDayKey(int i) => 'trashSaw$i';

/// Every key the [TrashClock] is kept under.
final trashClockKeys = [
  trashSeenKey,
  trashSawKey,
  trashLiftKey,
  trashLiftToKey,
  trashMarkKey,
  trashMarkBootKey,
  trashMarkAtKey,
  trashCarryKey,
  trashCarryBootKey,
  trashCarryAtKey,
  for (var i = 0; i < TrashClock.window; i++) trashSawDayKey(i),
];

/// Notes, through [writer], that the book just made believes [today]:
/// a new book has nothing in its trash yet, so its clock starts from the
/// day the person makes it rather than waiting for days said (a book
/// restored or opened again starts afresh, [TrashClock]).
void markTrashStarted(RowWriter writer, DateTime today) {
  final day = today.difference(DateTime.utc(1970)).inDays;
  writer
    ..setMeta(trashSeenKey, day)
    ..setMeta(trashSawKey, 1)
    ..setMeta(trashSawDayKey(0), day);
}

/// A number for the name of a start of the phone, as the book keeps it:
/// the same each time for the same name, below 2^30.
int bootNumber(String boot) {
  var n = 0;
  for (final unit in boot.codeUnits) {
    n = (n * 31 + unit) % 1000000007;
  }
  return n;
}

/// Where [keptTrashClock] reads the phone's uptime (review 134 #1): how
/// long since the start of the phone named `boot`, sleep included. The
/// composition root gives the phone's (`AppUptime`), [refresh]ed as a
/// book opens; until then this run of the app stands in, each start of
/// it counted as a start of the phone.
abstract final class TrashUptime {
  /// Reads the phone's uptime again, for [now] to go from.
  static Future<void> Function()? refresh;

  /// The uptime now.
  static ({String boot, Duration up}) Function() now = _ownRun;

  static final _run = 'run-${Random().nextInt(1 << 30)}';
  static final _runWatch = Stopwatch()..start();
  static ({String boot, Duration up}) _ownRun() =>
      (boot: _run, up: _runWatch.elapsed);
}

/// The [TrashClock] [store] keeps, which keeps itself there as it moves
/// on, through [whenQuiet] (no write meanwhile on a worker). The time no
/// setting moves it goes by is the phone's uptime ([TrashUptime], read
/// again now) when [clock] is the phone's; [clock] itself when it is one
/// standing in for it (a test's, moved only when told; set back, it
/// counts as the phone started again). Kept best effort: one not kept
/// leaves the trash going by the day kept before, or lifting again what
/// it lifted (`Ledger` notes a lift made only once its entries are kept,
/// and keeps entries moved back only once the day they wait from is
/// kept): it lets go of less, never more (review 130 #8). A mark not kept
/// leaves the one before, from which less time looks to have passed.
Future<TrashClock> keptTrashClock(
  EncryptedDatabase store,
  Future<void> Function(FutureOr<void> Function() then) whenQuiet, [
  Clock clock = const SystemClock(),
]) async {
  DateTime? day(String key) => switch (store.meta(key)) {
    final days? when days >= 0 => DateTime.utc(1970).add(Duration(days: days)),
    _ => null,
  };
  int days(DateTime day) => day.difference(DateTime.utc(1970)).inDays;
  int orNone(DateTime? day) => day == null ? -1 : days(day);
  final count = (store.meta(trashSawKey) ?? 0).clamp(0, TrashClock.window);
  final RunTime Function() running;
  if (clock is SystemClock) {
    await TrashUptime.refresh?.call();
    running = () {
      final now = TrashUptime.now();
      return (boot: bootNumber(now.boot), up: now.up);
    };
  } else {
    final epoch = DateTime.utc(1970);
    running = () => (boot: 0, up: clock.now().value.difference(epoch));
  }
  PaceMark? kept(String dayKey, String bootKey, String atKey) =>
      switch ((day(dayKey), store.meta(bootKey), store.meta(atKey))) {
        (final d?, final b?, final at?) => (
          day: d,
          boot: b,
          // Exception to the motion scale: a kept reading of the phone's
          // clock, not a movement.
          at: Duration(milliseconds: at),
        ),
        _ => null,
      };
  void keepMark(RowWriter w, PaceMark? mark, List<String> keys) {
    w
      ..setMeta(keys[0], orNone(mark?.day))
      ..setMeta(keys[1], mark?.boot ?? -1)
      ..setMeta(keys[2], mark?.at.inMilliseconds ?? -1);
  }

  const markKeys = [trashMarkKey, trashMarkBootKey, trashMarkAtKey];
  const carryKeys = [trashCarryKey, trashCarryBootKey, trashCarryAtKey];
  return TrashClock(
    seen: day(trashSeenKey),
    saw: [for (var i = 0; i < count; i++) ?day(trashSawDayKey(i))],
    liftFrom: day(trashLiftKey),
    liftTo: day(trashLiftToKey),
    running: running,
    mark: kept(markKeys[0], markKeys[1], markKeys[2]),
    carry: kept(carryKeys[0], carryKeys[1], carryKeys[2]),
    keep: (clock) {
      final (seen, saw, liftFrom, liftTo, mark, carry) = (
        clock.seen,
        clock.saw,
        clock.liftFrom,
        clock.liftTo,
        clock.mark,
        clock.carry,
      );
      unawaited(
        whenQuiet(
          () => store.write((w) {
            w.setMeta(trashSeenKey, orNone(seen));
            w.setMeta(trashSawKey, saw.length);
            w.setMeta(trashLiftKey, orNone(liftFrom));
            w.setMeta(trashLiftToKey, orNone(liftTo));
            for (final (i, d) in saw.indexed) {
              w.setMeta(trashSawDayKey(i), days(d));
            }
            keepMark(w, mark, markKeys);
            keepMark(w, carry, carryKeys);
          }, counts: false),
        ).catchError((Object error, StackTrace stack) {
          ErrorLog.instance.record(ErrorSteps.trashExpiry, error, stack);
        }),
      );
    },
  );
}
