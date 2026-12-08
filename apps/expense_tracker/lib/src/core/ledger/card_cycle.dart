import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart';
import 'package:ledger_accounts/billing.dart';

import 'models/models.dart';

/// What each period bills of [total] paid in [count] instalments, in
/// order: equal parts rounded down, the whole remainder in the first, as
/// Taiwan's card issuers bill it; all of it at once below two.
List<int> installmentAmounts(int total, int count) =>
    count < 2 ? [total] : installmentShares(total, count);

/// How the app bills a card ([BillingPolicy]), by the card's own
/// schedule ([CardBilling]): the one policy the statements, a card's page
/// and 我的帳戶 read.
final class ScheduleBilling implements BillingPolicy {
  const ScheduleBilling();

  @override
  BillingDays billingDays(Account card, {DateTime? close}) {
    final schedule = card.schedule;
    if (close == null) {
      return (closing: schedule.closingDay, due: schedule.dueDay);
    }
    final day = _day(close);
    return (closing: schedule.closingDayOn(day), due: schedule.dueDayOn(day));
  }

  @override
  (DateTime, DateTime, DateTime) statementOf(Account card, DateTime day) {
    final end = _utc(card.schedule.cycleFor(_day(day)).closesOn);
    final (start, due) = card.cycleEnding(end);
    return (start, end, due);
  }

  @override
  (DateTime, DateTime, DateTime) closedBy(Account card, DateTime day) =>
      statementOf(card, card.closingOn(day));

  @override
  int billedPeriods(Account card, Entry e, DateTime at) =>
      card.billedPeriods(e, at);
}

/// A card's billing cycle, by the ledger's own schedule: when its
/// statements close, moved closes and earlier billing days included, and
/// how much of a purchase each statement has billed. A statement closes at
/// the end of its day.
extension CardBilling on Account {
  /// The billing days, their history and the moved closes, as the ledger
  /// keeps them.
  CardSchedule get schedule => _schedules[this] ??= _scheduleOf(this);

  /// Whether the statement scheduled to close on [scheduled] may close on
  /// [closesOn] instead ([closesMoved]).
  bool canMoveClose(DateTime scheduled, DateTime closesOn) =>
      closesMoved(scheduled, closesOn) != null;

  /// The card's moved closes once the statement scheduled to close on
  /// [scheduled] closes on [closesOn] instead; null when it may not: a
  /// close the schedule has, moved a week at most, still before the
  /// payment, and strictly between the closes before and after it, so no
  /// statement is lost (review 96 #2).
  ///
  /// A statement a change of billing days joined into the first close on
  /// the new days (R59 #2) moves as one: every scheduled close of it
  /// closes on [closesOn], so the move cannot split it again into a
  /// statement of a few days (review 96 #1).
  Map<DateTime, DateTime>? closesMoved(DateTime scheduled, DateTime closesOn) {
    final plain = _plainOf(this);
    final joined = _joined(plain, scheduled);
    final moved = {...closes};
    // A joined statement moves a week from its latest scheduled close,
    // the first on the new days; the earlier ones go as far as it does
    // (review 104 #4).
    final latest = joined.reduce((a, b) => a.isAfter(b) ? a : b);
    for (final close in joined) {
      if (_override(
            plain,
            close,
            closesOn,
            into: close == latest ? null : latest,
          ) ==
          null) {
        return null;
      }
      // Back on its own day: no move left to keep (review 104 #2).
      if (close == closesOn) {
        moved.remove(close);
      } else {
        moved[close] = closesOn;
      }
    }
    final after = _withCloses(plain, moved);
    final first = joined.reduce((a, b) => a.isBefore(b) ? a : b);
    final last = joined.reduce((a, b) => a.isAfter(b) ? a : b);
    final before = plain.cycleFor(_day(first)).scheduledStartsAfter;
    final next = plain
        .cycleFor(_day(last.add(const Duration(days: 1))))
        .scheduledClose;
    final day = _day(closesOn);
    if (after.datesOf(before).$1.compareTo(day) >= 0 ||
        after.datesOf(next).$1.compareTo(day) <= 0) {
      return null;
    }
    return moved;
  }

  /// The scheduled closes of [plain] that close as one with [scheduled]:
  /// it, those moved onto the same day, and the scheduled close that day
  /// is, when it is one (R59 #2 joins the old days' close into it).
  Set<DateTime> _joined(CardSchedule plain, DateTime scheduled) {
    final on = closes[scheduled];
    if (on == null) return {scheduled};
    final day = _day(on);
    return {
      scheduled,
      for (final MapEntry(:key, :value) in closes.entries)
        if (value == on) key,
      if (plain.lastCloseOn(day) == day) _utc(day),
    };
  }

  /// The latest scheduled close of the statement [scheduled] closes as
  /// one with: the day the bank schedules it on, which the
  /// picker marks and a move is a week from (review 104 #4, #6).
  DateTime latestJoined(DateTime scheduled) =>
      _joined(_plainOf(this), scheduled).reduce((a, b) => a.isAfter(b) ? a : b);

  /// The first and last day the statement scheduled to close on
  /// [scheduled] may close on ([closesMoved]); null when none.
  (DateTime, DateTime)? closeMoveRange(DateTime scheduled) {
    final from = latestJoined(scheduled);
    DateTime? first;
    DateTime? last;
    for (var shift = -_moveDays; shift <= _moveDays; shift++) {
      final day = from.add(Duration(days: shift));
      if (closesMoved(scheduled, day) == null) continue;
      first ??= day;
      last = day;
    }
    return first == null ? null : (first, last!);
  }

  /// The card's moved closes without what a change of billing days put
  /// there for a change made again before it came: every close joined
  /// into [replaced], that change's first close (R59 #2), and moves of
  /// closes the schedule no longer has (review 104 #1).
  Map<DateTime, DateTime> closesWithout(DateTime replaced) {
    final plain = _plainOf(this);
    final on = closes[replaced];
    return {
      for (final MapEntry(:key, :value) in closes.entries)
        if (key != replaced &&
            value != replaced &&
            (on == null || value != on) &&
            plain.lastCloseOn(_day(key)) == _day(key))
          key: value,
    };
  }

  /// The card's moved closes with the statement under way on [today]
  /// joined into the first close on new days, [into] (R59 #2): when the
  /// scheduled close of that statement falls within [gap] before [into],
  /// every scheduled close of it closes on [into], however it was moved
  /// (review 104 #1, #2). Null when it is not joined.
  Map<DateTime, DateTime>? closesJoinedInto(
    DateTime today,
    DateTime into,
    Duration gap,
  ) {
    final plain = _plainOf(this);
    final open = _utc(schedule.cycleFor(_day(today)).scheduledClose);
    if (!open.isBefore(into) || into.difference(open) > gap) return null;
    final joined = {...closes};
    for (final close in _joined(plain, open)) {
      if (close == into) {
        joined.remove(close);
        continue;
      }
      if (_override(plain, close, into, into: into) == null) return null;
      joined[close] = into;
    }
    return joined;
  }

  /// The last statement closing on or before [day].
  DateTime closingOn(DateTime day) => _utc(schedule.lastCloseOn(_day(day)));

  /// The first statement close after [end], as it may have been moved:
  /// the close of the cycle that starts the day after [end].
  DateTime closeAfter(DateTime end) =>
      _utc(schedule.cycleFor(_day(end.add(const Duration(days: 1)))).closesOn);

  /// The statement whose last day is [end]: its first day and when it
  /// must be paid.
  (DateTime, DateTime) cycleEnding(DateTime end) {
    final cycle = schedule.cycleFor(_day(end));
    return (
      _utc(cycle.startsAfter).add(const Duration(days: 1)),
      _utc(cycle.dueOn),
    );
  }

  /// How much of [e], charged on this card, has reached its statements by
  /// [at]: all of it, or the instalments billed so far.
  int billed(Entry e, DateTime at) {
    final count = e.installments;
    if (count < 2) return e.amount;
    final periods = billedPeriods(e, at);
    return installmentShares(e.amount, count).take(periods).fold(0, _sum);
  }

  /// Each instalment of [e], charged on this card: the day its statement
  /// closes, from when it counts, and its share. What has been billed by
  /// a day is the sum of the shares up to it, as [billed] works it out.
  ///
  /// Kept with the entry for as long as this card stays as it is: an entry
  /// and a card never change, a card with new billing days is a new one.
  List<(DateTime, int)> billingSteps(Entry e) {
    final kept = _steps[e];
    if (kept != null && identical(kept.$1, this)) return kept.$2;
    final steps = _stepsOf(e);
    _steps[e] = (this, steps);
    return steps;
  }

  List<(DateTime, int)> _stepsOf(Entry e) {
    final count = e.installments;
    if (count < 2) return [(e.date, e.amount)];
    final shares = installmentShares(e.amount, count).toList();
    return [
      for (final (k, day) in installmentBillingDays(
        schedule,
        _day(e.date),
        count,
      ).indexed)
        (_utc(day), shares[k]),
    ];
  }

  /// What [refund], paid back on this card, changes of what the card is
  /// billed for [purchase], the purchase in instalments it gives back,
  /// [refunds] being every refund of it: domain's
  /// `refundedInstalments`, the one rule (more billed positive; it comes
  /// to nothing). Empty for a refund of anything else, or kept on
  /// another account: it cancels no instalment of this card.
  List<(DateTime, int)> cancelledBy(
    Entry refund,
    Entry purchase,
    List<Entry> refunds,
  ) {
    if (!_cancels(refund, purchase)) return const [];
    final mine = [
      for (final r in refunds)
        if (_cancels(r, purchase)) r,
    ];
    final at = mine.indexWhere((r) => r.id == refund.id);
    if (at < 0) return const [];
    final changes = refundedInstalments(
      [for (final (day, share) in billingSteps(purchase)) (_day(day), share)],
      [for (final r in mine) (_day(r.date), r.amount)],
    );
    return [for (final (day, change) in changes[at]) (_utc(day), change)];
  }

  bool _cancels(Entry refund, Entry purchase) =>
      purchase.type == EntryType.expense &&
      purchase.installments > 1 &&
      purchase.account == id &&
      refund.account == id &&
      refund.type == EntryType.income &&
      refund.refundOf == purchase.id;

  /// What of [purchase] is still to be billed after the end of [at], its
  /// [refunds] dated by then having cancelled what they did.
  int stillToBill(Entry purchase, List<Entry> refunds, DateTime at) {
    var left = 0;
    for (final (day, share) in billingSteps(purchase)) {
      if (day.isAfter(at)) left += share;
    }
    for (final r in refunds) {
      if (r.date.isAfter(at)) continue;
      for (final (day, change) in cancelledBy(r, purchase, refunds)) {
        if (day.isAfter(at)) left += change;
      }
    }
    return left;
  }

  /// What the first statement closing after the end of [at] bills of
  /// [purchase], its [refunds] dated by then having cancelled what they
  /// did, as [stillToBill] counts them: so the periods still to come add
  /// up to it. Nothing once every period is billed.
  int nextBilled(Entry purchase, List<Entry> refunds, DateTime at) {
    DateTime? next;
    var share = 0;
    for (final (day, part) in billingSteps(purchase)) {
      if (!day.isAfter(at)) continue;
      next ??= day;
      if (day == next) share += part;
    }
    if (next == null) return 0;
    for (final r in refunds) {
      if (r.date.isAfter(at)) continue;
      for (final (day, change) in cancelledBy(r, purchase, refunds)) {
        if (day == next) share += change;
      }
    }
    return share;
  }

  /// How many instalments of [e] have been billed by [at]: those whose
  /// statement has closed, on the ledger's own instalment schedule. In
  /// instalments, counted on [billingSteps], kept with the entry: walking
  /// every statement of a plan on each read made a balance rebuild three
  /// times slower (review 106 #2).
  int billedPeriods(Entry e, DateTime at) {
    if (e.installments < 1) return 0;
    final until = _utc(_day(at));
    if (e.installments < 2) {
      final close = installmentBillingDays(schedule, _day(e.date), 1).single;
      return _utc(close).isAfter(until) ? 0 : 1;
    }
    var periods = 0;
    for (final (day, _) in billingSteps(e)) {
      if (day.isAfter(until)) break;
      periods++;
    }
    return periods;
  }
}

int _sum(int a, int b) => a + b;

final _schedules = Expando<CardSchedule>('card schedule');

/// Each entry's billing steps, with the card they were worked out on.
final _steps = Expando<(Account, List<(DateTime, int)>)>('billing steps');

/// The card's schedule; moved closes the schedule cannot hold are left out.
CardSchedule _scheduleOf(Account a) => _withCloses(_plainOf(a), a.closes);

/// How far a close may be moved either way: a week, as banks do around a
/// holiday (`CardCycleOverride`).
const _moveDays = CardCycleOverride.maxShiftDays;

/// The card's billing days and their history, without its moved closes.
CardSchedule _plainOf(Account a) {
  // A history the schedule cannot hold loses its latest changes first,
  // so statements before them keep their dates.
  late CardSchedule plain;
  for (var keep = a.history.length; keep >= 0; keep--) {
    try {
      plain = CardSchedule(
        closingDay: a.closingDay ?? CardSchedule.defaultClosingDay,
        dueDay: a.dueDay ?? CardSchedule.defaultDueDay,
        history: a.history.sublist(0, keep),
      );
      break;
    } on CreditCardException {
      if (keep == 0) rethrow;
    }
  }
  return plain;
}

/// [plain] with the statements of [closes] (scheduled close to the day
/// it closes on) moved; a change the schedule refuses is left out.
CardSchedule _withCloses(CardSchedule plain, Map<DateTime, DateTime> closes) {
  // A close is joined into a later one when it closes on that one's day,
  // or on the day that one is moved to (R59 #2, review 96 #1): the latest
  // such close, or null.
  DateTime? joinedInto(DateTime scheduled, DateTime closesOn) {
    DateTime? into;
    final day = _day(closesOn);
    if (closesOn.isAfter(scheduled) && plain.lastCloseOn(day) == day) {
      into = closesOn;
    }
    for (final MapEntry(:key, :value) in closes.entries) {
      if (key.isAfter(scheduled) &&
          value == closesOn &&
          (into == null || key.isAfter(into))) {
        into = key;
      }
    }
    return into;
  }

  final overrides = [
    for (final MapEntry(key: scheduled, value: closesOn) in closes.entries)
      ?_override(
        plain,
        scheduled,
        closesOn,
        into: joinedInto(scheduled, closesOn),
      ),
  ];
  return overrides.isEmpty
      ? plain
      : CardSchedule(
          closingDay: plain.closingDay,
          dueDay: plain.dueDay,
          history: plain.history,
          overrides: overrides,
        );
}

/// The statement of [plain] scheduled to close on [scheduled] closing on
/// [closesOn] instead; null when the schedule cannot hold it. Joined
/// [into] a later scheduled close (R59 #2), it is one statement with
/// that one and due when it is: on the new days, not the old (review 106
/// #1), and it may move as far as that one may.
CardCycleOverride? _override(
  CardSchedule plain,
  DateTime scheduled,
  DateTime closesOn, {
  DateTime? into,
}) {
  try {
    final close = _day(scheduled);
    final override = CardCycleOverride(
      scheduledClose: close,
      closesOn: _day(closesOn),
      dueOn: plain.datesOf(into == null ? close : _day(into)).$2,
      joined: into != null,
    );
    CardSchedule(
      closingDay: plain.closingDay,
      dueDay: plain.dueDay,
      history: plain.history,
      overrides: [override],
    );
    return override;
  } on CreditCardException {
    // A close the schedule cannot hold: none.
    return null;
  }
}

BusinessDate _day(DateTime d) => BusinessDate(d.year, d.month, d.day);

DateTime _utc(BusinessDate d) => d.asUtcMidnight;
