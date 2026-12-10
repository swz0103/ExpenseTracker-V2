import 'dart:math' show Random;

import 'package:core/constants/retention.dart';

import 'models/trashed.dart' show TrashStamp;

export 'models/trashed.dart' show TrashStamp;

/// A look at the time: the phone's clock (`wall`, which the person may
/// set to anything), and how long since the start of the phone named
/// `boot` (`up`: `elapsedRealtime`, sleep included, which no setting
/// moves). Where the phone does not tell its uptime, the app's own run
/// stands in for its start, and `up` is a stopwatch since the run began,
/// which only ever says less time passed.
typedef TrashLook = ({DateTime wall, int boot, Duration up});

/// A [TrashClock] as it stands, for what is worked out away from it (the
/// book read on a worker).
typedef TrashCut = ({int clock, Duration elapsed});

/// The time the trash counts (COR-03, review 137): an entry deleted is
/// let go for good only once [trashRetention] has passed for real since,
/// whatever is done to the phone's clock.
///
/// The book keeps one count of time ([elapsed]) that only ever grows,
/// and grows by no more than the time that passed. At each look ([look]:
/// the book opened, the app returned to, an entry deleted) it adds
/// ([credit]), from the look before:
///
/// - In the same start of the phone, its uptime grown: the lesser of how
///   far the phone's clock and the uptime moved on. The uptime is the
///   time that passed, so a clock set on, however often, gains nothing;
///   a clock set back adds nothing (and loses the person only the time
///   until the next look).
/// - Otherwise (the phone started again, its uptime not told, or no look
///   before): the lesser of how far the clock moved on and
///   [startAllowance]. Nothing tells how long the phone was off, so each
///   start may count up to a day more than passed.
///
/// An entry deleted keeps the count of then ([stamp]) and is let go once
/// the count is [trashRetention] past it ([goneAt]). So an entry is never
/// let go before [trashRetention] has passed since it was deleted, less
/// a day for each start of the phone since (each cold start of the app,
/// where the phone does not tell its uptime): the clock set on a day
/// ahead at each of 30 restarts of the phone is the least that clears
/// the trash early.
///
/// The book names its count ([id], made at random when it starts one): an
/// entry kept by another count, or by none (a backup restored, a book
/// brought up from a version before this count), is taken as deleted when
/// this count started, at nought, as it was already in the book then.
final class TrashClock {
  TrashClock({
    required this.id,
    this._elapsed = Duration.zero,
    this._last,
    required this.look,
    this.keep,
  });

  /// A count started now, under a new [id].
  TrashClock.started({
    required TrashLook Function() look,
    void Function(TrashClock clock)? keep,
  }) : this(id: newId(), look: look, keep: keep);

  /// A count going by [today] alone, as a book with nowhere to keep
  /// itself (the preview, a test of something else) goes: each day on
  /// counts a day. It looks at [today] first as it starts.
  factory TrashClock.byDay(DateTime Function() today) {
    final epoch = DateTime.utc(1970);
    return TrashClock.started(
      look: () {
        final day = today();
        return (wall: day, boot: 0, up: day.difference(epoch));
      },
    )..observe();
  }

  /// How much more than passed one start of the phone may add.
  static const startAllowance = Duration(days: 1);

  /// A new name for a count: never 0, below 2^31.
  static int newId() => Random.secure().nextInt((1 << 31) - 1) + 1;

  /// The name of this count, kept with the book.
  final int id;

  /// The time counted so far.
  Duration get elapsed => _elapsed;
  Duration _elapsed;

  /// The last look; null before any.
  TrashLook? get last => _last;
  TrashLook? _last;

  /// The time now, as [TrashLook] tells it.
  final TrashLook Function() look;

  /// Told each time the count moves on, to keep it with the book.
  final void Function(TrashClock clock)? keep;

  /// This count as it stands.
  TrashCut get cut => (clock: id, elapsed: _elapsed);

  /// How much a look [now] adds to the count, the look before being
  /// [last]: never more than passed, but [startAllowance] for a start of
  /// the phone between.
  static Duration credit(TrashLook? last, TrashLook now) {
    if (last == null) return Duration.zero;
    final wall = now.wall.difference(last.wall);
    if (wall <= Duration.zero) return Duration.zero;
    final sameStart = now.boot == last.boot && now.up >= last.up;
    final most = sameStart ? now.up - last.up : startAllowance;
    return wall < most ? wall : most;
  }

  /// Looks at the time, adds what passed since the last look, and has
  /// the count kept; the count now.
  Duration observe() {
    final now = look();
    _elapsed += credit(_last, now);
    _last = now;
    keep?.call(this);
    return _elapsed;
  }

  /// The stamp of an entry deleted now: the count just looked at.
  TrashStamp stamp() {
    observe();
    return (clock: id, at: _elapsed);
  }

  /// How long, by this count, an entry stamped [since] has been deleted.
  Duration ageOf(TrashStamp? since) => ageAt(cut, since);

  /// Whether an entry stamped [since] is to be let go.
  bool letsGo(TrashStamp? since) => goneAt(cut, since);

  /// How many days more an entry stamped [since] is kept: whole days,
  /// rounded up, none when it is due.
  int daysLeft(TrashStamp? since) {
    final left = trashRetention - ageOf(since);
    if (left <= Duration.zero) return 0;
    const day = Duration.microsecondsPerDay;
    return (left.inMicroseconds + day - 1) ~/ day;
  }

  /// How long, by [cut], an entry stamped [since] has been deleted: one
  /// of another count, or none, since [cut]'s started.
  static Duration ageAt(TrashCut cut, TrashStamp? since) {
    final at = since != null && since.clock == cut.clock
        ? since.at
        : Duration.zero;
    final age = cut.elapsed - at;
    return age.isNegative ? Duration.zero : age;
  }

  /// Whether, by [cut], an entry stamped [since] is to be let go.
  static bool goneAt(TrashCut cut, TrashStamp? since) =>
      ageAt(cut, since) >= trashRetention;
}
