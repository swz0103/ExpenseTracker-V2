import 'package:core/foundation_values.dart' show BusinessDate, HolidayCalendar;

import '../diagnostics/error_log.dart';
import '../diagnostics/error_steps.dart';
import '../formatting/json_fields.dart';
import '../platform/saved_state.dart';

/// The part of [HolidaysKept] to follow.
enum HolidaysTopic {
  /// The days off of every year downloaded.
  days,
}

/// The exchange's days off of the years downloaded, kept on this phone in
/// a file of their own (`StateFolder`): the same for everyone, so kept
/// plain; not in the book, as they can be downloaded again.
final class HolidaysKept extends SavedState<HolidaysTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  HolidaysKept() : super(HolidaysTopic.values);

  static const savedAs = StatePart(
    'holidays',
    keys: ['marketDaysOff', 'holidaysTried'],
  );

  static final _none = HolidayCalendar(
    years: const {},
    holidays: const {},
    workdays: const {},
  );

  var _days = _none;

  /// The day the exchange was last asked, so it is not asked again on it.
  BusinessDate? get tried => _tried;
  BusinessDate? _tried;

  /// The days off of every year downloaded.
  HolidayCalendar get days => _days;

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _tried = switch (json.text('holidaysTried')) {
      final text? => _dayOf(text),
      _ => null,
    };
    final kept = json.object('marketDaysOff');
    if (kept == null) return;
    var days = _none;
    for (final key in kept.json.keys) {
      final year = int.tryParse(key);
      final listed = kept.object(key)?.json;
      if (year == null || listed == null) continue;
      final off = {
        for (final day in listed.keys) _dayOf(day): '${listed[day]}',
      };
      // A day that cannot be read, or of another year: the year is
      // downloaded again rather than kept with a day missing.
      if (off.isEmpty || off.keys.any((day) => day?.year != year)) continue;
      days = days.withYearsOf(
        HolidayCalendar(
          years: {year},
          holidays: {
            for (final MapEntry(:key, :value) in off.entries) key!: value,
          },
          workdays: const {},
        ),
      );
    }
    _days = days;
  }

  static BusinessDate? _dayOf(String text) {
    try {
      return BusinessDate.parse(text);
    } on FormatException catch (error, stack) {
      // Written by this class: another text costs only its own year.
      ErrorLog.instance.record(ErrorSteps.preferencesRead, error, stack);
      return null;
    }
  }

  @override
  Map<String, Object?> get plainFields => {
    'holidaysTried': ?_tried?.toString(),
    'marketDaysOff': {
      for (final year in _days.years)
        '$year': {
          for (final MapEntry(key: day, value: name) in _days.holidays.entries)
            if (day.year == year) '$day': name,
        },
    },
  };

  @override
  List<Object?> of(HolidaysTopic topic) => switch (topic) {
    HolidaysTopic.days => [_tried, _days.years.length, ..._days.holidays.keys],
  };

  /// Notes that the exchange was asked on [day], and keeps [found], a
  /// year's days off, when it answered with one.
  void keep(BusinessDate day, HolidayCalendar? found) => change(() {
    _tried = day;
    if (found != null) _days = _days.withYearsOf(found);
  });
}
