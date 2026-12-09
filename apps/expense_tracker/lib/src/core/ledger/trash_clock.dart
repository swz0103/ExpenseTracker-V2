import 'package:core/constants/retention.dart';

/// Which day the trash goes by when it lets go of what it keeps (COR-03,
/// WP4-B3).
///
/// The trash is the one way back from a deletion made by mistake, and it
/// lets an entry go for good [trashRetention] after it was deleted. The
/// phone's clock can be set wrong, on or back, and put right; the trash
/// keeps to these rules whatever it does:
///
/// - It goes by the latest day it ever believed ([seen]), which never
///   moves back: a clock put back lets nothing go sooner (review 122 #2).
/// - An entry deleted while the clock is behind that day is kept as
///   deleted on it ([deletedOn]), not on the day the clock said, months
///   back.
/// - A day on from the one believed is believed at once when it is at
///   most [step] on from it and from the last day the clock said: the day
///   turning, or a phone left closed over a long weekend. A clock set on
///   a few days, then right, then on again, is so never believed further
///   than [step] ahead.
/// - Further on, the trash believes what the clock said on [believedAfter]
///   of the last [window] different days it looked ([saw]): the latest
///   day that many of them reached. A clock set far on for one or two of
///   them is never believed, however long apart they are; a phone opened
///   once a week has its trash go by the day two weeks back, and empty
///   (review 122 #3: it never did).
/// - While the clock is behind, or the trash goes by a day well behind
///   the one it then believes (a clock set back before it first looked),
///   time passes that the trash cannot see: what was deleted then is kept
///   as deleted on the day believed next ([lift]), its 30 days counted
///   from there.
/// - An entry deleted on a day after the one believed keeps that day
///   while the clock said it lately, or a day after it; once none of the
///   last [window] days it said, nor the day believed, comes up to it (a
///   clock that ran ahead and was put right since), it is kept as deleted
///   on the latest of them ([latest], `Ledger`, review 119), not on the
///   day believed, which may be well back.
final class TrashClock {
  TrashClock({
    this._seen,
    List<DateTime> saw = const [],
    this._liftFrom,
    this.keep,
  }) : _saw = [...saw];

  /// How far on from the day believed, and from the last day the clock
  /// said, a day is believed at once.
  static const step = Duration(days: 3);

  /// Of how many of the last different days the clock said a day must
  /// have been reached before it is believed, out of [window].
  static const believedAfter = 3;

  /// How many of the last different days the clock said are kept.
  static const window = 5;

  /// The latest day believed; null before any. It never moves back.
  DateTime? get seen => _seen;
  DateTime? _seen;

  /// The last different days the clock said, at most [window], the last
  /// of them last.
  List<DateTime> get saw => List.unmodifiable(_saw);
  final List<DateTime> _saw;

  /// The first day of those an entry deleted on is to be kept as deleted
  /// on the day believed next ([lift]); null when there are none.
  DateTime? get liftFrom => _liftFrom;
  DateTime? _liftFrom;

  /// The latest of the day believed and the last days the clock said;
  /// null before any.
  DateTime? get latest => _saw.fold(
    _seen,
    (top, day) => top == null || day.isAfter(top) ? day : top,
  );

  /// Told each time [seen], [saw] or [liftFrom] changes, to keep them for
  /// the next opening.
  final void Function(DateTime seen, List<DateTime> saw, DateTime? liftFrom)?
  keep;

  /// The day an entry deleted [today] (the phone's day) is kept as deleted
  /// on: [today], or the day believed when the clock is behind it (kept
  /// as deleted on the day believed next, [lift]).
  DateTime deletedOn(DateTime today) {
    final seen = _seen;
    if (seen == null || !today.isBefore(seen)) return today;
    if (_lower(seen)) _kept();
    return seen;
  }

  /// Entries kept as deleted on `from` or later, before `to`, the day
  /// believed now, to be kept as deleted on `to`; null when there are
  /// none to move ([lifted] once moved).
  ({DateTime from, DateTime to})? get lift {
    final from = _liftFrom;
    final seen = _seen;
    return from != null && seen != null && seen.isAfter(from)
        ? (from: from, to: seen)
        : null;
  }

  /// The entries of [lift] were moved.
  void lifted() {
    if (_liftFrom == null) return;
    _liftFrom = null;
    _kept();
  }

  /// Notes [day] as the first of a [lift], if before the one noted;
  /// whether it was.
  bool _lower(DateTime day) {
    final from = _liftFrom;
    if (from != null && !day.isBefore(from)) return false;
    _liftFrom = day;
    return true;
  }

  void _kept() => keep?.call(_seen!, List.unmodifiable(_saw), _liftFrom);

  /// The first day the trash still keeps an entry deleted on, [today]
  /// being the phone's day: an entry deleted before it is let go. Those
  /// of a [lift] not made yet are kept.
  DateTime from(DateTime today) {
    final high = _seen;
    final last = _saw.lastOrNull;
    var seen = high ?? today;
    var changed = false;
    final saw = last == today ? _saw : [..._saw, today];
    if (saw.length > window) saw.removeRange(0, saw.length - window);
    if (high != null && today.isBefore(high)) changed = _lower(high);
    if (high != null && today.isAfter(high)) {
      if (!today.isAfter(high.add(step)) &&
          !today.isAfter((last ?? high).add(step))) {
        seen = today;
      } else if (saw.length >= believedAfter) {
        // The latest day [believedAfter] of the days kept reached; what
        // was deleted after the day believed before, and before it, was
        // deleted by a clock the trash did not believe.
        final reached = ([...saw]..sort())[saw.length - believedAfter];
        if (reached.isAfter(high)) {
          seen = reached;
          _lower(high.add(const Duration(days: 1)));
        }
      }
    }
    if (changed || seen != high || !identical(saw, _saw)) {
      _seen = seen;
      if (!identical(saw, _saw)) {
        _saw
          ..clear()
          ..addAll(saw);
      }
      _kept();
    }
    final from = seen.subtract(trashRetention);
    final waiting = lift?.from;
    return waiting != null && waiting.isBefore(from) ? waiting : from;
  }
}
