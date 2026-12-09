import 'dart:async' show FutureOr;

import 'package:storage/storage.dart' show EncryptedDatabase;

import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';
import '../trash_clock.dart';

/// Where the book keeps its [TrashClock] beside the records: the latest
/// day the trash believed, and the last different days the clock said
/// ([TrashClock.saw]: how many, then each), as days since 1970-01-01 (a
/// day held as a UTC midnight). Not carried by a backup: a book restored
/// starts afresh, believing its first day. A version before WP4-B3 kept
/// a day far on and a count of days instead (`trashAhead`,
/// `trashAheadDays`): no longer read, the days said start afresh.
const trashSeenKey = 'trashSeen';
const trashSawKey = 'trashSaw';

/// The day of [TrashClock.liftFrom], or -1 when there is none.
const trashLiftKey = 'trashLift';

/// The key of the [i]th day of [TrashClock.saw].
String trashSawDayKey(int i) => 'trashSaw$i';

/// The [TrashClock] [store] keeps, which keeps itself there as it moves
/// on, through [whenQuiet] (no write meanwhile on a worker). Kept best
/// effort: one not kept leaves the trash going by the day kept before,
/// which lets go of less, never more.
TrashClock keptTrashClock(
  EncryptedDatabase store,
  Future<void> Function(FutureOr<void> Function() then) whenQuiet,
) {
  DateTime? day(String key) => switch (store.meta(key)) {
    final days? when days >= 0 => DateTime.utc(1970).add(Duration(days: days)),
    _ => null,
  };
  int days(DateTime day) => day.difference(DateTime.utc(1970)).inDays;
  final count = (store.meta(trashSawKey) ?? 0).clamp(0, TrashClock.window);
  return TrashClock(
    seen: day(trashSeenKey),
    saw: [for (var i = 0; i < count; i++) ?day(trashSawDayKey(i))],
    liftFrom: day(trashLiftKey),
    keep: (seen, saw, liftFrom) =>
        whenQuiet(
          () => store.write((w) {
            w.setMeta(trashSeenKey, days(seen));
            w.setMeta(trashSawKey, saw.length);
            w.setMeta(trashLiftKey, liftFrom == null ? -1 : days(liftFrom));
            for (final (i, d) in saw.indexed) {
              w.setMeta(trashSawDayKey(i), days(d));
            }
          }, counts: false),
        ).catchError((Object error, StackTrace stack) {
          ErrorLog.instance.record(ErrorSteps.trashExpiry, error, stack);
        }),
  );
}
