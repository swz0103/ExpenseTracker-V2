import 'dart:math' show Random;

import 'package:core/constants/retention.dart';

import 'models/trashed.dart' show TrashStamp;

export 'models/trashed.dart' show TrashStamp;

/// A look at the time: the phone's clock (`wall`, which the person may
/// set to anything), and how long since the start of the phone named
/// `boot` (`up`: `elapsedRealtime`, sleep included, which no setting
/// moves). `told`: whether the phone told both, by its own count of
/// starts (`BOOT_COUNT`). Where it does not, the app's own run stands in
/// for its start, and `up` is a stopwatch since the run began, which only
/// ever says less time passed.
typedef TrashLook = ({DateTime wall, int boot, Duration up, bool told});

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
/// ([credit]), from the look before, never more than the phone's clock
/// moved on (a clock set back adds nothing, and loses the person only the
/// time until the next look), and of that:
///
/// - In the same start of the phone, its uptime grown: as far as the
///   uptime moved on. The uptime is the time that passed, so a clock set
///   on, however often, gains nothing.
/// - Both looks told by the phone (`told`), but not the same
///   start (review 139, MED-1): an uptime gone back means the phone
///   started again after the look before, so at least the uptime now has
///   passed; one grown, under another name (the phone started again, or
///   only its count of starts changed), at least as far as it grew. As
///   much, or [startAllowance] where that is more.
/// - Otherwise (the app's run standing in for the phone's start, or no
///   look before): [startAllowance]. Nothing tells how long the phone was
///   off.
///
/// So each start of the phone may count up to a day more than passed,
/// never more; and a look a month after the last, the phone started
/// again a week ago, counts that week, not only a day.
///
/// An entry deleted keeps the count of then ([stamp]) and is let go once
/// the count is [trashRetention] past it ([goneAt]). So an entry is never
/// let go before [trashRetention] has passed since it was deleted, less
/// a day for each start of the phone since (each cold start of the app,
/// where the phone does not tell its uptime): the clock set on a day
/// ahead at each of 30 restarts of the phone is the least that clears
/// the trash early.
///
/// The book names its count ([id], made at random when it starts one). An
/// entry kept by another count, or by none (a backup restored, a book
/// brought up from a version before this count, one a version that
/// stamps none wrote), is not let go by it: the book gives it a stamp of
/// this count as it opens (`decodeBook`, review 139 LOW-4), and it is
/// kept its whole time from then.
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
        return (wall: day, boot: 0, up: day.difference(epoch), told: false);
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
    final most = _passed(last, now);
    return wall < most ? wall : most;
  }

  /// The most that can have passed between [last] and [now], by the
  /// uptime: a start of the phone between may count [startAllowance].
  static Duration _passed(TrashLook last, TrashLook now) {
    final grown = now.up - last.up;
    final sameStart = now.told == last.told && now.boot == last.boot;
    if (sameStart && !grown.isNegative) return grown;
    if (!now.told || !last.told) return startAllowance;
    // The phone's own uptime, on one isolate: it never goes back in one
    // start of the phone, so gone back, this start began after [last].
    final passed = grown.isNegative ? now.up : grown;
    return passed > startAllowance ? passed : startAllowance;
  }

  /// Looks at the time, adds what passed since the last look, and has
  /// the count kept, unless [kept] is false; the count now.
  Duration observe({bool kept = true}) {
    final now = look();
    _elapsed += credit(_last, now);
    _last = now;
    if (kept) keep?.call(this);
    return _elapsed;
  }

  /// The stamp of an entry deleted now: the count just looked at. Not
  /// kept on its own (review 140 R140-8): the entry goes to the trash
  /// with the count written in the same write (`BookTrashCount.keepWith`),
  /// one write, not two.
  TrashStamp stamp() {
    observe(kept: false);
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

  /// How long, by [cut], an entry stamped [since] has been deleted: none
  /// for one of another count, or of none, until it is stamped by this
  /// one.
  static Duration ageAt(TrashCut cut, TrashStamp? since) {
    if (since == null || since.clock != cut.clock) return Duration.zero;
    final age = cut.elapsed - since.at;
    return age.isNegative ? Duration.zero : age;
  }

  /// Whether, by [cut], an entry stamped [since] is to be let go.
  static bool goneAt(TrashCut cut, TrashStamp? since) =>
      ageAt(cut, since) >= trashRetention;
}
