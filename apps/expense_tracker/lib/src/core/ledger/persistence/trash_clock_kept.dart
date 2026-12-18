import 'dart:async' show FutureOr, unawaited;
import 'dart:convert' show jsonEncode;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:core/constants/retention.dart';
import 'package:core/time/clock.dart';
import 'package:storage/storage.dart' show EncryptedDatabase, RowWriter;

import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';
import '../trash_clock.dart';
import 'book_opening.dart' show TrashExpiry;
import 'write_batch.dart' show WriteBatch;

/// Where the book keeps its [TrashClock] beside the records: its name
/// ([TrashClock.id]), the time it counted, in milliseconds, and its last
/// look (the phone's clock in milliseconds since 1970, the start of the
/// phone, and the uptime in milliseconds). The start is kept as
/// [bootNumber] names it where the app's run stood in for the phone, and
/// as `-1 - number` where the phone told the start and the uptime (review
/// 139, LOW-3): one key, written at once, so a look is never read as told
/// by a key another version left beside it (review 142, LOW-1). The key a
/// version before kept that in ([trashLookToldKey]) is written 0, so a
/// version that still reads it takes every look as not told. Not
/// carried by a backup: a book restored starts a count of its own, from
/// which what its trash holds is kept its whole time again. A book made
/// again from its records (`LedgerVault.salvage`) or sealed with new keys
/// keeps them ([trashClockKeys]). The keys a version before kept (the day
/// believed, the days said, a lift, a pace mark and a carry) are no
/// longer read.
const trashClockKey = 'trashClock';
const trashElapsedKey = 'trashElapsed';
const trashLookWallKey = 'trashLookWall';
const trashLookBootKey = 'trashLookBoot';
const trashLookUpKey = 'trashLookUp';
const trashLookToldKey = 'trashLookTold';

/// Every key the [TrashClock] is kept under.
const trashClockKeys = [
  trashClockKey,
  trashElapsedKey,
  trashLookWallKey,
  trashLookBootKey,
  trashLookUpKey,
  trashLookToldKey,
];

/// [clock] as the book keeps it, by key ([trashClockKeys]).
Map<String, int> trashClockMeta(TrashClock clock) {
  final last = clock.last;
  return {
    trashClockKey: clock.id,
    trashElapsedKey: clock.elapsed.inMilliseconds,
    trashLookWallKey: last?.wall.millisecondsSinceEpoch ?? -1,
    trashLookBootKey: last == null
        ? -1
        : (last.told ? -1 - last.boot : last.boot),
    trashLookUpKey: last?.up.inMilliseconds ?? -1,
    trashLookToldKey: 0,
  };
}

/// The [TrashClock] [meta] keeps ([trashClockMeta]), looking at the time
/// through [look]; a new count when it keeps none.
TrashClock trashClockOf(
  int? Function(String key) meta, {
  required TrashLook Function() look,
  void Function(TrashClock clock)? keep,
}) {
  final id = meta(trashClockKey);
  if (id == null || id <= 0) return TrashClock.started(look: look, keep: keep);
  final (counted, wall, boot, up) = (
    meta(trashElapsedKey) ?? 0,
    meta(trashLookWallKey),
    meta(trashLookBootKey),
    meta(trashLookUpKey),
  );
  return TrashClock(
    id: id,
    // Exception to the motion scale: kept readings of clocks, not
    // movements.
    elapsed: Duration(milliseconds: counted < 0 ? 0 : counted),
    last: wall != null && boot != null && up != null && wall >= 0 && up >= 0
        ? (
            wall: DateTime.fromMillisecondsSinceEpoch(wall, isUtc: true),
            boot: boot < 0 ? -1 - boot : boot,
            // Exception to the motion scale: a kept uptime, not a movement.
            up: Duration(milliseconds: up),
            told: boot < 0,
          )
        : null,
    look: look,
    keep: keep,
  );
}

/// Writes [clock] as it stands now through [writer].
void writeTrashClock(RowWriter writer, TrashClock clock) {
  for (final MapEntry(:key, :value) in trashClockMeta(clock).entries) {
    writer.setMeta(key, value);
  }
}

/// A number for the name of a start of the phone, as the book keeps it:
/// the same each time for the same name, below 2^30. Two names may share
/// one: then they are taken as one start, and the uptime alone is
/// counted, never more than passed.
int bootNumber(String boot) {
  var n = 0;
  for (final unit in boot.codeUnits) {
    n = (n * 31 + unit) % 1000000007;
  }
  return n;
}

/// The phone's uptime as the trash reads it (review 134 #1): how long
/// since the start of the phone named `boot`, sleep included, and whether
/// the phone told it (`told`) or the app's run stood in.
abstract interface class PhoneUptime {
  /// Reads the phone's uptime again, for [now] to go from.
  Future<void> refresh();

  /// The uptime now.
  ({String boot, Duration up, bool told}) now();

  /// One that never moves: no time passes by it.
  static const PhoneUptime still = _Still();
}

final class _Still implements PhoneUptime {
  const _Still();

  @override
  Future<void> refresh() async {}

  @override
  ({String boot, Duration up, bool told}) now() =>
      (boot: '', up: Duration.zero, told: false);
}

/// Where [keptTrashClock] reads the phone's uptime: one hook ([phone],
/// review 142), the phone's (`AppUptime`) given at the composition root,
/// [PhoneUptime.refresh]ed as a book opens. Until then (a test of
/// something else), [PhoneUptime.still]: no time passes by it, and
/// nothing is let go.
abstract final class TrashUptime {
  /// The phone's uptime.
  static PhoneUptime phone = PhoneUptime.still;

  /// A test's phone: how a book's count looks at the time, over its
  /// clock's ([trashLookOf]); null for the clock's.
  @visibleForTesting
  static TrashLook Function()? look;
}

/// How [keptTrashClock] looks at the time by [clock]: the phone's uptime
/// ([TrashUptime.phone]) when [clock] is the phone's; when it is one
/// standing in for it (a test's, moved only when told), its own time as
/// the uptime too, one start of the phone throughout.
TrashLook Function() trashLookOf(Clock clock) {
  if (clock is SystemClock) {
    return () {
      final (:boot, :up, :told) = TrashUptime.phone.now();
      return (
        wall: clock.now().value.toUtc(),
        boot: bootNumber(boot),
        up: up,
        told: told,
      );
    };
  }
  final epoch = DateTime.utc(1970);
  return () {
    final wall = clock.now().value.toUtc();
    return (wall: wall, boot: 0, up: wall.difference(epoch), told: false);
  };
}

/// The [TrashClock] [store] keeps, looking at the time through [look],
/// looked at now, which keeps itself there as it moves on, through
/// [whenQuiet] (no write meanwhile on a worker), as it stands when
/// written: never one it stood at before. The phone's uptime is read
/// again first ([PhoneUptime.refresh]).
///
/// [going], the count already going for this book, goes on when it is
/// the one [store] keeps: read again after a change was refused, the book
/// counts on, never from what was kept before. Kept best effort: a count
/// not kept leaves the one before, from which less has passed. An entry
/// goes to the trash only with the count it was stamped by kept with it,
/// or later (`SqlLedgerDataSource.keep`).
Future<TrashClock> keptTrashClock(
  EncryptedDatabase store,
  Future<void> Function(FutureOr<void> Function() then) whenQuiet, {
  required TrashLook Function() look,
  TrashClock? going,
}) async {
  await TrashUptime.phone.refresh();
  void keep(TrashClock c) => unawaited(
    whenQuiet(() => store.write((w) => writeTrashClock(w, c), counts: false))
        .catchError((Object error, StackTrace stack) {
          ErrorLog.instance.record(ErrorSteps.trashExpiry, error, stack);
        }),
  );
  final kept = going != null && going.id == store.meta(trashClockKey)
      ? going
      : trashClockOf(store.meta, look: look, keep: keep);
  kept.observe();
  return kept;
}

/// The trash's count of one book as its data source keeps it: read as
/// the book opens ([read]), the same one again for as long as it is open
/// (review 134 #4), and kept with any entry it stamped ([keepWith]).
final class BookTrashCount {
  BookTrashCount(this._store, this._whenQuiet, this._time);

  final EncryptedDatabase _store;
  final Future<void> Function(FutureOr<void> Function() then) _whenQuiet;

  /// The phone's clock, or a test's standing in for it ([trashLookOf]).
  final Clock _time;

  /// The count, once [read].
  TrashClock get clock => _clock!;
  TrashClock? _clock;

  /// Reads the count ([keptTrashClock]), looked at now: what has expired
  /// is by it, the entries of the trash and the notes of deletions.
  Future<TrashExpiry> read() async {
    final count = _clock = await keptTrashClock(
      _store,
      _whenQuiet,
      look: TrashUptime.look ?? trashLookOf(_time),
      going: _clock,
    );
    return count.cut;
  }

  /// The note of a deletion at [at] (the phone's clock, in milliseconds
  /// since 1970), with the count as it stands: its name, and the time it
  /// had counted, for the note to be forgotten [trashRetention] after by
  /// the count, never by the phone's clock (`noteGoneAt`, review 139
  /// LOW-2); none before it is [read]. Ahead of the count kept, the note
  /// is only kept longer.
  String note(int at) => jsonEncode({
    'at': at,
    if (_clock case final count?) ...{
      'clock': count.id,
      'counted': count.elapsed.inMilliseconds,
    },
  });

  /// Writes the count as it stands through [w] with [batch], when it puts
  /// entries in the trash: in the same write, or the one before, so a
  /// stamp is never kept ahead of the count kept (COR-03).
  void keepWith(WriteBatch batch, RowWriter w) =>
      metaFor(batch).forEach(w.setMeta);

  /// What [keepWith] writes for [batch], as the book's meta: none when it
  /// stamps no entry. A plain map, for a write on a worker to carry in
  /// the same transaction as the rows.
  Map<String, int> metaFor(WriteBatch batch) => switch (_clock) {
    final count? when batch.trash.isNotEmpty => trashClockMeta(count),
    _ => const {},
  };
}
