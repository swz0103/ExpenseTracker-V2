import 'dart:async' show FutureOr;

import 'package:storage/storage.dart' show EncryptedDatabase;

import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';
import '../trash_clock.dart';

/// Where the book keeps its [TrashClock] beside the records: the last
/// day the trash believed, and the last day seen far on from it, each as
/// days since 1970-01-01 (a day held as a UTC midnight), and how many
/// days in a row so far on were seen. Not carried by a backup: a book
/// restored starts afresh, believing its first day.
const trashSeenKey = 'trashSeen';
const trashAheadKey = 'trashAhead';
const trashAheadDaysKey = 'trashAheadDays';

/// The [TrashClock] [store] keeps, which keeps itself there as it moves
/// on, through [whenQuiet] (no write meanwhile on a worker). Kept best
/// effort: one not kept leaves the trash going by the day kept before,
/// which lets go of less, never more.
TrashClock keptTrashClock(
  EncryptedDatabase store,
  Future<void> Function(FutureOr<void> Function() then) whenQuiet,
) {
  DateTime? day(String key) => switch (store.meta(key)) {
    final days? => DateTime.utc(1970).add(Duration(days: days)),
    null => null,
  };
  int days(DateTime day) => day.difference(DateTime.utc(1970)).inDays;
  final seen = day(trashSeenKey);
  final ahead = day(trashAheadKey);
  return TrashClock(
    seen: seen,
    // None is kept as the day believed itself, never one far on from it.
    ahead: ahead == seen ? null : ahead,
    // None kept, by the version before: the one day far on it kept.
    aheadDays: store.meta(trashAheadDaysKey),
    keep: (seen, ahead, aheadDays) =>
        whenQuiet(
          () => store.write((w) {
            w.setMeta(trashSeenKey, days(seen));
            w.setMeta(trashAheadKey, days(ahead ?? seen));
            w.setMeta(trashAheadDaysKey, aheadDays);
          }, counts: false),
        ).catchError((Object error, StackTrace stack) {
          ErrorLog.instance.record(ErrorSteps.trashExpiry, error, stack);
        }),
  );
}
