import 'dart:async' show FutureOr;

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

/// The key of the [i]th day of [TrashClock.saw].
String trashSawDayKey(int i) => 'trashSaw$i';

/// Every key the [TrashClock] is kept under.
final trashClockKeys = [
  trashSeenKey,
  trashSawKey,
  trashLiftKey,
  trashLiftToKey,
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

/// The [TrashClock] [store] keeps, which keeps itself there as it moves
/// on, through [whenQuiet] (no write meanwhile on a worker), its run of
/// the app timed from now: by a stopwatch, which no setting of the
/// phone's clock moves, when [clock] is the phone's; by [clock] itself
/// when it is one standing in for it (a test's, moved only when told). Kept best effort: one not kept leaves the
/// trash going by the day kept before, or lifting again what it lifted
/// (`Ledger` notes a lift made only once its entries are kept, and keeps
/// entries moved back only once the day they wait from is kept): it lets
/// go of less, never more (review 130 #8).
TrashClock keptTrashClock(
  EncryptedDatabase store,
  Future<void> Function(FutureOr<void> Function() then) whenQuiet, [
  Clock clock = const SystemClock(),
]) {
  DateTime? day(String key) => switch (store.meta(key)) {
    final days? when days >= 0 => DateTime.utc(1970).add(Duration(days: days)),
    _ => null,
  };
  int days(DateTime day) => day.difference(DateTime.utc(1970)).inDays;
  int orNone(DateTime? day) => day == null ? -1 : days(day);
  final count = (store.meta(trashSawKey) ?? 0).clamp(0, TrashClock.window);
  final watch = Stopwatch()..start();
  final start = clock.now().value;
  final running = clock is SystemClock
      ? () => watch.elapsed
      : () => clock.now().value.difference(start);
  return TrashClock(
    seen: day(trashSeenKey),
    saw: [for (var i = 0; i < count; i++) ?day(trashSawDayKey(i))],
    liftFrom: day(trashLiftKey),
    liftTo: day(trashLiftToKey),
    running: running,
    keep: (seen, saw, liftFrom, liftTo) =>
        whenQuiet(
          () => store.write((w) {
            w.setMeta(trashSeenKey, orNone(seen));
            w.setMeta(trashSawKey, saw.length);
            w.setMeta(trashLiftKey, orNone(liftFrom));
            w.setMeta(trashLiftToKey, orNone(liftTo));
            for (final (i, d) in saw.indexed) {
              w.setMeta(trashSawDayKey(i), days(d));
            }
          }, counts: false),
        ).catchError((Object error, StackTrace stack) {
          ErrorLog.instance.record(ErrorSteps.trashExpiry, error, stack);
        }),
  );
}
