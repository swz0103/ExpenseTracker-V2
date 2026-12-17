import 'package:core/foundation_values.dart';

enum CreditCardError { invalidInput }

final class CreditCardException implements Exception {
  const CreditCardException(this.code);
  final CreditCardError code;
  @override
  String toString() => 'CreditCardException(${code.name})';
}

/// Billing days that applied until a change took effect.
final class CardScheduleChange {
  CardScheduleChange({
    required this.until,
    required this.closingDay,
    required this.dueDay,
  }) {
    _checkDays(closingDay, dueDay);
  }

  /// The first close on the newer days; these days applied before it.
  final BusinessDate until;
  final int closingDay;
  final int dueDay;
}

/// The issuer's actual dates for one statement, when they differ from the
/// schedule.
final class CardCycleOverride {
  /// [scheduledClose] closing on [closesOn] instead, a week either way at
  /// most ([maxShiftDays]); a close [joined] into the next on new billing
  /// days (R59 #2) may move as far as that one may: [maxJoinedShiftDays].
  CardCycleOverride({
    required this.scheduledClose,
    required this.closesOn,
    required this.dueOn,
    bool joined = false,
  }) {
    final shift = _utc(closesOn).difference(_utc(scheduledClose)).inDays.abs();
    if (shift > (joined ? maxJoinedShiftDays : maxShiftDays) ||
        closesOn.compareTo(dueOn) >= 0) {
      throw const CreditCardException(CreditCardError.invalidInput);
    }
  }

  /// How far a bank moves a close, around a holiday.
  static const maxShiftDays = 7;

  /// How far a close joined into the next may move: the week to the next
  /// (R59 #2), and that one's week (review 104 #4).
  static const maxJoinedShiftDays = 14;

  final BusinessDate scheduledClose;
  final BusinessDate closesOn;
  final BusinessDate dueOn;
}

/// A card's billing days over time and the issuer's moved closes: which
/// statement a day falls in, when it closes and when it is due. The ledger
/// and the screens both ask this.
final class CardSchedule {
  /// The day a card's statement closes when none is set: the 1st.
  static const defaultClosingDay = 1;

  /// The day a card's statement is due when none is set: the 15th.
  static const defaultDueDay = 15;

  CardSchedule({
    required this.closingDay,
    required this.dueDay,
    List<CardScheduleChange> history = const [],
    List<CardCycleOverride> overrides = const [],
  }) : history = List.unmodifiable(history),
       overrides = List.unmodifiable(overrides) {
    _checkDays(closingDay, dueDay);
    for (final (i, change) in this.history.indexed) {
      final until = change.until;
      // A change takes effect on a close of the newer closing day.
      final newer = i + 1 < this.history.length
          ? this.history[i + 1].closingDay
          : closingDay;
      final earlier = i == 0 ? null : this.history[i - 1].until;
      if (until != _day(until.year, until.month, newer) ||
          (earlier != null && until.compareTo(earlier) <= 0)) {
        throw const CreditCardException(CreditCardError.invalidInput);
      }
    }
    final scheduled = <BusinessDate>{};
    for (final override in this.overrides) {
      if (!scheduled.add(override.scheduledClose) ||
          _nominalClose(override.scheduledClose) != override.scheduledClose) {
        throw const CreditCardException(CreditCardError.invalidInput);
      }
    }
  }

  /// The billing days in effect now, since the last [history] change.
  final int closingDay;
  final int dueDay;

  /// Earlier billing days, oldest first, so past statements keep their
  /// dates after a change.
  final List<CardScheduleChange> history;
  final List<CardCycleOverride> overrides;

  /// Each month's scheduled closes and the days they actually close on,
  /// by year and month, worked out once for this schedule: plans in
  /// instalments on the same card walk the same months (review 106 #2).
  final _months = <(int, int), List<(BusinessDate, BusinessDate)>>{};

  /// The day each moved close closes on, by its scheduled day.
  late final Map<BusinessDate, BusinessDate> _moved = {
    for (final o in overrides) o.scheduledClose: o.closesOn,
  };

  /// The scheduled closes of [month] of [year], each with the day it
  /// actually closes on.
  List<(BusinessDate, BusinessDate)> _closingIn(int year, int month) =>
      _months[(year, month)] ??= [
        for (final close in _closesIn(year, month))
          (close, _moved[close] ?? close),
      ];

  /// The statement cycle containing [date], with the billing days in
  /// effect then and any actual dates the issuer used. A statement closes
  /// at the end of its day.
  CardCycle cycleFor(BusinessDate date) {
    final closes = _closesAround(date);
    final actual = [for (final close in closes) datesOf(close)];
    for (var i = 1; i < closes.length; i++) {
      if (date.compareTo(actual[i].$1) <= 0) {
        return CardCycle(
          startsAfter: actual[i - 1].$1,
          closesOn: actual[i].$1,
          dueOn: actual[i].$2,
          scheduledStartsAfter: closes[i - 1],
          scheduledClose: closes[i],
        );
      }
    }
    throw const CreditCardException(CreditCardError.invalidInput);
  }

  /// The last statement close on or before [date].
  BusinessDate lastCloseOn(BusinessDate date) {
    final cycle = cycleFor(date);
    return date == cycle.closesOn ? cycle.closesOn : cycle.startsAfter;
  }

  /// When the statement scheduled to close on [scheduledClose] actually
  /// closes and is due.
  (BusinessDate, BusinessDate) datesOf(BusinessDate scheduledClose) {
    for (final override in overrides) {
      if (override.scheduledClose == scheduledClose) {
        return (override.closesOn, override.dueOn);
      }
    }
    // Due on the first due day after the close: the same month when the
    // due day comes later in it, otherwise the next. Which is told by the
    // days as set, not as a short month cuts them: a card closing on the
    // 30th and due on the 31st is due the day after closing in February
    // too, not a month later, once both fall on the 28th.
    final close = scheduledClose;
    final (closingDay, dueDay) = _daysOn(close);
    if (dueDay > closingDay) {
      final due = _day(close.year, close.month, dueDay);
      return (
        close,
        due.compareTo(close) > 0 ? due : close.addDays(dueDay - closingDay),
      );
    }
    final following = _month(close.year, close.month, 1);
    return (close, _day(following.$1, following.$2, dueDay));
  }

  /// Scheduled closes from three months before [date] to three after.
  List<BusinessDate> _closesAround(BusinessDate date) {
    final closes = <BusinessDate>[];
    for (var offset = -3; offset <= 3; offset++) {
      final (year, month) = _month(date.year, date.month, offset);
      closes.addAll(_closesIn(year, month));
    }
    return closes;
  }

  /// The scheduled closes in [month] of [year], in order.
  List<BusinessDate> _closesIn(int year, int month) {
    final days = {...history.map((h) => h.closingDay), closingDay};
    final found = <BusinessDate>{
      for (final day in days)
        if (_daysOn(_day(year, month, day)).$1 == day) _day(year, month, day),
    };
    return found.toList()..sort();
  }

  /// The closes of [count] statements in a row, from the one [date]
  /// falls in: each the close [cycleFor] gives the day after the one
  /// before, worked out in one walk over the scheduled closes rather than
  /// a window of seven months a statement (review 106 #2). Past the last
  /// month a date may be in, the rest close with the last statement there
  /// (review 106 #3).
  List<BusinessDate> statementCloses(BusinessDate date, int count) {
    final result = <BusinessDate>[];
    if (count < 1) return result;
    // From three months before, as cycleFor looks: a close earlier than
    // that cannot reach the day.
    var (year, month) = _month(date.year, date.month, -3);
    final closes = <BusinessDate>[];
    final actual = <BusinessDate>[];
    // The last month walked is the one before the last a date may be in:
    // a close in it can be due the month after.
    bool more() {
      if (year == maxYear && month == 12) return false;
      for (final (close, on) in _closingIn(year, month)) {
        closes.add(close);
        actual.add(on);
      }
      (year, month) = shiftMonth(year, month, 1);
      return true;
    }

    var day = date;
    var i = 1;
    while (result.length < count) {
      while (i >= closes.length) {
        if (!more()) {
          // Past the last month: the rest with the last close found.
          final last = result.isEmpty ? actual.last : result.last;
          while (result.length < count) {
            result.add(last);
          }
          return result;
        }
      }
      if (day.compareTo(actual[i]) <= 0) {
        result.add(actual[i]);
        day = actual[i].addDays(1);
      }
      i++;
    }
    return result;
  }

  /// The closing day in effect on [date].
  int closingDayOn(BusinessDate date) => _daysOn(date).$1;

  /// The due day in effect on [date].
  int dueDayOn(BusinessDate date) => _daysOn(date).$2;

  BusinessDate _nominalClose(BusinessDate date) {
    final (closing, _) = _daysOn(date);
    return _day(date.year, date.month, closing);
  }

  (int, int) _daysOn(BusinessDate date) {
    for (final change in history) {
      if (date.compareTo(change.until) < 0) {
        return (change.closingDay, change.dueDay);
      }
    }
    return (closingDay, dueDay);
  }
}

void _checkDays(int closingDay, int dueDay) {
  if (closingDay < 1 || closingDay > 31 || dueDay < 1 || dueDay > 31) {
    throw const CreditCardException(CreditCardError.invalidInput);
  }
}

DateTime _utc(BusinessDate date) => date.asUtcMidnight;

/// One statement period. The scheduled dates are the nominal ones the
/// card's billing days give; installments are billed by them.
final class CardCycle {
  CardCycle({
    required this.startsAfter,
    required this.closesOn,
    required this.dueOn,
    BusinessDate? scheduledStartsAfter,
    BusinessDate? scheduledClose,
  }) : scheduledStartsAfter = scheduledStartsAfter ?? startsAfter,
       scheduledClose = scheduledClose ?? closesOn {
    if (startsAfter.compareTo(closesOn) >= 0 ||
        closesOn.compareTo(dueOn) >= 0 ||
        this.scheduledStartsAfter.compareTo(this.scheduledClose) >= 0) {
      throw const CreditCardException(CreditCardError.invalidInput);
    }
  }

  final BusinessDate startsAfter;
  final BusinessDate closesOn;
  final BusinessDate dueOn;
  final BusinessDate scheduledStartsAfter;
  final BusinessDate scheduledClose;

  /// Whether an installment scheduled to close on [close] is billed here.
  bool bills(BusinessDate close) =>
      close.compareTo(scheduledStartsAfter) > 0 &&
      close.compareTo(scheduledClose) <= 0;
}

(int, int) _month(int year, int month, int offset) {
  final result = shiftMonth(year, month, offset);
  if (result.$1 < minYear || result.$1 > maxYear) {
    throw const CreditCardException(CreditCardError.invalidInput);
  }
  return result;
}

BusinessDate _day(int year, int month, int requested) {
  final last = monthEnd(year, month).day;
  return BusinessDate(year, month, requested > last ? last : requested);
}
