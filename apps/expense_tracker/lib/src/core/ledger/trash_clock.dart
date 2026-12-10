import 'package:core/constants/retention.dart';

/// A range of the trash's days to be kept as deleted on a later one
/// ([TrashClock.lift]).
typedef TrashLift = ({DateTime from, DateTime to});

/// Which day the trash goes by when it lets go of what it keeps (COR-03,
/// WP4-B3, review 130).
///
/// The trash is the one way back from a deletion made by mistake, and it
/// lets an entry go for good [trashRetention] after it was deleted. The
/// phone's clock can be set wrong, on or back, flip between two days, and
/// be put right; the trash keeps to these rules whatever it does:
///
/// - It goes by the day it believes ([seen]). A clock put back lets
///   nothing go sooner (review 122 #2): the day believed moves back only
///   once the clock said days behind it on [believedAfter] different days
///   in a row, to the latest of them, and then lets go of less. So a
///   clock that ran on and was believed, put right since, does not keep
///   what is deleted from then on for as long as it ran on (review 130
///   #5). Before it believes any day (a book made, restored or brought
///   up from a version before these rules), it lets nothing go.
/// - An entry deleted while the clock is behind that day is kept as
///   deleted on it ([deletedOn]), not on the day the clock said.
/// - A day on from the one believed is believed at once when it is at
///   most [step] on from it and from the last day the clock said: the day
///   turning, or a phone left closed over a long weekend.
/// - Further on, the trash believes the earliest of the last
///   [believedAfter] different days the clock said ([saw], each day once,
///   however often the clock came back to it): a clock that flips between
///   a day far on and the right one is never believed far on (review 130
///   #1); one that stays far on for [believedAfter] different days is, as
///   a right one would be; a phone opened once a week has its trash go by
///   the day two weeks back.
/// - In one run of the app, a day is looked at only up to [step] on for
///   each [pace] the app has run ([running]: time no clock setting
///   moves) since the last look it looked at: a clock set on a few days
///   at a time, look after look within minutes, or flipping to a day far
///   on, is not looked at (review 130 #1, #5). The first look of a run
///   always is; a day further on waits for the app to run on, or to
///   start again.
/// - Whenever the trash may have lost time it cannot see (the clock said
///   a day behind the one believed), what is kept as deleted from then on
///   ([liftFrom]) is, at the next day believed by the clock saying it on
///   [believedAfter] different days, kept as deleted on that day
///   ([lift]), its 30 days counted from there: such a jump is time the
///   trash did not see pass, or a clock set wrong. So are those kept as
///   deleted on a day after the one believed before the jump.
/// - An entry is never kept as deleted on a day before the one it was
///   (review 130 #2): one deleted on a day the clock said far on keeps
///   that day, and goes 30 days after the day believed reaches it. No
///   clock can tell a clock that ran ahead and was put right (review
///   119) from one that was right and was set back since; the trash
///   shows how long it still keeps each entry, and the person can let one
///   go sooner.
final class TrashClock {
  TrashClock({
    this._seen,
    List<DateTime> saw = const [],
    this._liftFrom,
    this._liftTo,
    this.keep,
    this.running,
  }) : _saw = _distinct(saw);

  /// How far on from the day believed, and from the last day the clock
  /// said, a day is believed at once.
  static const step = Duration(days: 3);

  /// Of how many of the last different days the clock said a day must
  /// be the earliest before it is believed.
  static const believedAfter = 3;

  /// How many of the last different days the clock said are kept.
  static const window = 5;

  /// What [from] gives before any day is believed: nothing is let go.
  static final beforeAll = DateTime.utc(1);

  /// The day believed; null before any. It moves back only once the clock
  /// said days behind it on [believedAfter] different days in a row.
  DateTime? get seen => _seen;
  DateTime? _seen;

  /// The last different days the clock said, at most [window], each once,
  /// the one said last last.
  List<DateTime> get saw => List.unmodifiable(_saw);
  final List<DateTime> _saw;

  /// The first day of those an entry deleted on is to be kept as deleted
  /// on the next day believed after a jump ([lift]); null when there are
  /// none.
  DateTime? get liftFrom => _liftFrom;
  DateTime? _liftFrom;

  /// The day believed after a jump, to which those from [liftFrom] are
  /// still to be moved; null when there is none to make.
  DateTime? get liftTo => _liftTo;
  DateTime? _liftTo;

  /// Told each time [seen], [saw], [liftFrom] or [liftTo] changes, to keep
  /// them for the next opening.
  final void Function(
    DateTime? seen,
    List<DateTime> saw,
    DateTime? liftFrom,
    DateTime? liftTo,
  )?
  keep;

  /// How long this run of the app has run, by a clock no setting of the
  /// phone's moves; null to go without (as in tests of other things).
  final Duration Function()? running;

  /// How long this run must run for the day it looks at to move on
  /// [step] more ([running]).
  static const pace = Duration(hours: 1);

  /// The later of the day said and the day believed at the last look
  /// this run looked at, and when it was.
  DateTime? _runDay;
  Duration _runAt = Duration.zero;

  /// The day an entry deleted [today] (the phone's day) is kept as deleted
  /// on: [today], or the day believed when the clock is behind it.
  DateTime deletedOn(DateTime today) {
    final seen = _seen;
    if (seen == null || !today.isBefore(seen)) return today;
    if (_lower(seen)) _kept();
    return seen;
  }

  /// Entries kept as deleted on `from` or later, before `to`, to be kept
  /// as deleted on `to`; null when there are none to move ([lifted] once
  /// moved and kept).
  TrashLift? get lift {
    final from = _liftFrom;
    final to = _liftTo;
    return from != null && to != null && to.isAfter(from)
        ? (from: from, to: to)
        : null;
  }

  /// The entries of [done] (a [lift]) were moved, and kept so: nothing
  /// is to be lifted until time is lost again. One lowered or moved on
  /// since is left to be made.
  void lifted(TrashLift done) {
    if (_liftFrom != done.from || _liftTo != done.to) return;
    _liftFrom = null;
    _liftTo = null;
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

  void _kept() =>
      keep?.call(_seen, List.unmodifiable(_saw), _liftFrom, _liftTo);

  /// The first day the trash still keeps an entry deleted on, [today]
  /// being the phone's day: an entry deleted before it is let go. Those
  /// of a [lift] not made yet are kept.
  DateTime from(DateTime today) {
    final high = _seen;
    var changed = high != null && today.isBefore(high) && _lower(high);
    if (_beyondRun(today, high)) {
      // Further on than this run of the app has lived: not looked at.
      if (changed) _kept();
      return _keptFrom();
    }
    final last = _saw.lastOrNull;
    final saw = last == today ? _saw : _distinct([..._saw, today]);
    var seen = high;
    if (high != null &&
        today.isAfter(high) &&
        !today.isAfter(high.add(step)) &&
        !today.isAfter((last ?? high).add(step))) {
      seen = today;
    }
    if (saw.length >= believedAfter) {
      final lately = saw.skip(saw.length - believedAfter);
      final reached = lately.reduce((a, b) => a.isBefore(b) ? a : b);
      final topped = lately.reduce((a, b) => a.isAfter(b) ? a : b);
      if (seen != null && topped.isBefore(seen)) {
        // Behind it on as many different days in a row: a clock that ran
        // on and was believed, put right since. What is deleted from now
        // on is kept as deleted on that day, and lifted should the clock
        // go on again.
        _lower(topped);
        changed = true;
        seen = topped;
      } else if (seen == null || reached.isAfter(seen)) {
        if (high != null) {
          // A jump: what was deleted since time was lost, or after the
          // day believed before, is kept as deleted on this day.
          _lower(high.add(const Duration(days: 1)));
          _liftTo = reached;
          changed = true;
        }
        seen = reached;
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
    return _keptFrom();
  }

  /// Whether [today] is further on than this run of the app may look at:
  /// more than [step] for each [pace] it has run since the last look it
  /// looked at, after the later of the day that look said and the day
  /// believed then. The first look of a run is looked at.
  bool _beyondRun(DateTime today, DateTime? high) {
    final running = this.running;
    if (running == null) return false;
    final now = running();
    final last = _runDay;
    if (last != null) {
      final paces = (now - _runAt).inSeconds ~/ pace.inSeconds;
      if (today.isAfter(last.add(step * paces))) return true;
    }
    _runDay = high != null && high.isAfter(today) ? high : today;
    _runAt = now;
    return false;
  }

  /// [from] as the day believed stands.
  DateTime _keptFrom() {
    final seen = _seen;
    if (seen == null) return beforeAll;
    final from = seen.subtract(trashRetention);
    final waiting = lift?.from;
    return waiting != null && waiting.isBefore(from) ? waiting : from;
  }

  /// [days], each once, where it was said last.
  static List<DateTime> _distinct(List<DateTime> days) {
    final out = <DateTime>[];
    for (final day in days) {
      out
        ..remove(day)
        ..add(day);
    }
    if (out.length > window) out.removeRange(0, out.length - window);
    return out;
  }
}
