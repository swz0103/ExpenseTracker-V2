import 'package:core/constants/retention.dart';

/// Which day the trash goes by when it lets go of what it keeps (COR-03).
///
/// The trash is the one way back from a deletion made by mistake, and it
/// lets an entry go for good [trashRetention] after it was deleted, by
/// the phone's clock. Set a year on for a moment, the clock once emptied
/// it at the next opening or turn of the day, past saving when the clock
/// was put right. So the day the trash goes by moves on with the clock
/// only so far at a time ([step]); a day further on is believed only
/// once a later day is seen after it, as a clock set wrong for a moment
/// never is. Until then the trash goes by the last day it believed, and
/// lets go of nothing more. A clock put back is believed at once: the
/// trash then lets go of less, never more. An entry deleted on a day
/// after the one believed (by a clock that ran ahead) counts as deleted
/// just now.
final class TrashClock {
  TrashClock({this._seen, this._ahead, this.keep});

  /// How far on from the last day believed a day is believed at once:
  /// a phone left closed over a long weekend.
  static const step = Duration(days: 3);

  /// The last day believed; null before any.
  DateTime? get seen => _seen;
  DateTime? _seen;

  /// A day seen further on than [step] from [seen], not believed yet;
  /// null when none.
  DateTime? get ahead => _ahead;
  DateTime? _ahead;

  /// Told each time [seen] or [ahead] changes, to keep them for the next
  /// opening.
  final void Function(DateTime seen, DateTime? ahead)? keep;

  /// The first day the trash still keeps an entry deleted on, [today]
  /// being the phone's day: an entry deleted before it is let go.
  DateTime from(DateTime today) {
    final seen = _seen;
    final ahead = _ahead;
    var believed = today;
    DateTime? next;
    if (seen != null && today.isAfter(seen.add(step))) {
      // Far on: believed once a later day follows a day so far on.
      if (ahead == null || !today.isAfter(ahead)) {
        believed = seen;
        next = today;
      }
    }
    if (believed != seen || next != ahead) {
      _seen = believed;
      _ahead = next;
      keep?.call(believed, next);
    }
    return believed.subtract(trashRetention);
  }
}
