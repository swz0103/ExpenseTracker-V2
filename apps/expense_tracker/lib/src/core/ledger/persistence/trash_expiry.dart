import 'dart:convert' show jsonEncode;

import 'package:storage/storage.dart' show RowChange, StoredRow;

import '../models/models.dart';
import '../trash_clock.dart' show TrashClock, TrashCut;
import 'codec/row_decoding.dart' show decodeBodies;
import 'write_batch.dart' show Collection;

/// The shelf noting when each record was deleted, by `collection/id`.
const goneShelf = 'gone';

/// What has expired as a book opens (`decodeBook`), by the trash's count
/// of time as it stands: the entries of the trash it lets go of, and the
/// notes of deletions as old ([noteGoneAt]).
typedef TrashExpiry = TrashCut;

/// Whether a note of a deletion, [note] as read, is let go by [cut]: once
/// [TrashClock.goneAt] by the count it was written under
/// (`BookTrashCount.note`), never by the phone's clock (review 139,
/// LOW-2). One under another count, or none (from a version before the
/// count, or a backup restored), is never let go: it is stamped anew as
/// the book opens ([_noteStampedAnew]) and kept its whole time from then.
/// One that cannot be read is left as it is.
bool noteGoneAt(TrashCut cut, Object? note) => switch (note) {
  {'at': num _, 'clock': final int clock, 'counted': final int counted}
      when clock == cut.clock =>
    // Exception to the motion scale: a kept count of time, not a movement.
    TrashClock.goneAt(cut, (clock: clock, at: Duration(milliseconds: counted))),
  _ => false,
};

/// [note], a note of a deletion not written under [cut]'s count, stamped
/// with the count as it stands (review 142, LOW-2): one a version before
/// the count wrote (`{'at': ms}`) was written while the same count ran,
/// perhaps yesterday, and aged from the count's start it would go at
/// once in a book counted past 30 days. One of [cut]'s count without
/// its time counted (damaged) is stamped anew too, else it would be
/// neither let go nor stamped, kept for good (review 145 R145-7). Null
/// for one of [cut]'s count, or one that cannot be read.
Map<String, Object?>? _noteStampedAnew(TrashCut cut, Object? note) =>
    switch (note) {
      {'clock': final int clock, 'counted': int _} when clock == cut.clock =>
        null,
      final Map<String, Object?> kept when kept['at'] is num => {
        ...kept,
        'clock': cut.clock,
        'counted': cut.elapsed.inMilliseconds,
      },
      _ => null,
    };

/// What has expired of the trash and of the notes of deletions (the rows
/// of [goneShelf]) as the book opens by its expiry (`decodeBook`):
/// nothing without one.
final class ExpiredAt {
  factory ExpiredAt(
    TrashExpiry? expiry,
    List<Trashed> trash,
    List<StoredRow>? gone,
  ) {
    if (expiry == null) return const ExpiredAt._({}, [], []);
    final rows = gone ?? const <StoredRow>[];
    final notes = decodeBodies([for (final row in rows) row.body]).values;
    return ExpiredAt._(
      dueOfTrash(trash, (t) => TrashClock.goneAt(expiry, t.since)),
      [
        for (final (i, row) in rows.indexed)
          if (noteGoneAt(expiry, notes[i])) row.id,
      ],
      [
        for (final (i, row) in rows.indexed)
          if (_noteStampedAnew(expiry, notes[i]) case final note?)
            RowChange.put(goneShelf, row.id, jsonEncode(note)),
      ],
    );
  }

  const ExpiredAt._(this.ids, this._forgotten, this.noted);

  /// The entries of the trash it lets go of.
  final Set<String> ids;

  /// The notes of deletions it lets go of, by id.
  final List<String> _forgotten;

  /// The notes of deletions stamped anew ([_noteStampedAnew]).
  final List<RowChange> noted;

  /// The rows dropped: each entry let go of, with its receipt, and each
  /// note as old.
  List<RowChange> get changes => [
    for (final id in ids) ...[
      RowChange.drop(Collection.trash.name, id),
      RowChange.drop(Collection.receipt.name, id),
    ],
    for (final id in _forgotten) RowChange.drop(goneShelf, id),
  ];
}

/// The entries of the trash with no stamp of the book's count of time
/// ([TrashCut]), stamped anew as the book opens (review 139, LOW-4): one
/// brought up from a version before the count, of a backup restored, or
/// written by a version that stamps none. The count never lets such an
/// entry go ([TrashClock.goneAt]); stamped with the count as it stands,
/// it is kept its whole time from now, never let go at once by a count
/// already long. Its row is written again as it was read, the stamp
/// aside, and keeps its place. The count is kept on its own as it is
/// read (`keptTrashClock`): a stamp ahead of the count kept, or of a count
/// not kept, only keeps the entry longer.
final class StampAnew {
  StampAnew(this._cut);

  final TrashCut? _cut;

  /// The records stamped anew, by entry id.
  final _records = <String, Map<String, Object?>>{};

  /// [t], read from [record]: stamped by the count, as it stands, where
  /// it is not.
  Trashed read(Map<String, Object?> record, Trashed t) {
    final cut = _cut;
    if (cut == null || t.since?.clock == cut.clock) return t;
    _records[t.entry.id] = {
      ...record,
      'clock': cut.clock,
      'at': cut.elapsed.inMilliseconds,
    };
    return t.stamped((clock: cut.clock, at: cut.elapsed));
  }

  /// The rows to write again, of the entries read into [trash]: never
  /// one set aside.
  Iterable<RowChange> changes(List<Trashed> trash) => [
    for (final t in trash)
      if (_records[t.entry.id] case final record?)
        RowChange.put(Collection.trash.name, t.entry.id, jsonEncode(record)),
  ];
}
