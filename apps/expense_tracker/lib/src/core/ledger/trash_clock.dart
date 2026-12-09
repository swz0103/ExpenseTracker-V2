import 'package:core/constants/retention.dart';

/// Which day the trash goes by when it lets go of what it keeps (COR-03).
///
/// The trash is the one way back from a deletion made by mistake, and it
/// lets an entry go for good [trashRetention] after it was deleted, by
/// the phone's clock. Set a year on for a moment, the clock once emptied
/// it at the next opening or turn of the day, past saving when the clock
/// was put right. So the day the trash goes by moves on with the clock
/// only so far at a time ([step]); a day further on is believed only
/// once [believedAfter] days in a row are seen so far on, each a day or
/// a few after the one before, as a clock set wrong for a moment, or for
/// a night with the app open, is not (review 119). Until then the trash
/// goes by the last day it believed, and lets go of nothing more. A clock
/// put back is believed at once: the trash then lets go of less, never
/// more. An entry deleted on a day after the one believed (by a clock
/// that ran ahead) counts as deleted on the day believed once no day far
/// on is pending ([ahead] null): `Ledger` keeps it so.
final class TrashClock {
  TrashClock({this._seen, this._ahead, int? aheadDays, this.keep})
    : _aheadDays = _ahead == null ? 0 : (aheadDays ?? 1);

  /// How far on from the last day believed a day is believed at once:
  /// a phone left closed over a long weekend.
  static const step = Duration(days: 3);

  /// How many days in a row so far on are seen before the last of them
  /// is believed.
  static const believedAfter = 3;

  /// The last day believed; null before any.
  DateTime? get seen => _seen;
  DateTime? _seen;

  /// The last day seen further on than [step] from [seen], not believed
  /// yet; null when none.
  DateTime? get ahead => _ahead;
  DateTime? _ahead;

  /// How many days in a row so far on were seen, up to [ahead]; 0 when
  /// none is.
  int get aheadDays => _aheadDays;
  int _aheadDays;

  /// Told each time [seen], [ahead] or [aheadDays] changes, to keep them
  /// for the next opening.
  final void Function(DateTime seen, DateTime? ahead, int aheadDays)? keep;

  /// The first day the trash still keeps an entry deleted on, [today]
  /// being the phone's day: an entry deleted before it is let go.
  DateTime from(DateTime today) {
    final seen = _seen;
    var believed = today;
    DateTime? ahead;
    var days = 0;
    if (seen != null && today.isAfter(seen.add(step))) {
      ahead = _ahead;
      days = _aheadDays;
      if (ahead == null ||
          today.isBefore(ahead) ||
          today.isAfter(ahead.add(step))) {
        // The first day so far on, or one that jumped from the last.
        ahead = today;
        days = 1;
      } else if (today.isAfter(ahead)) {
        ahead = today;
        days++;
      }
      if (days >= believedAfter) {
        ahead = null;
        days = 0;
      } else {
        believed = seen;
      }
    }
    if (believed != seen || ahead != _ahead || days != _aheadDays) {
      _seen = believed;
      _ahead = ahead;
      _aheadDays = days;
      keep?.call(believed, ahead, days);
    }
    return believed.subtract(trashRetention);
  }
}
