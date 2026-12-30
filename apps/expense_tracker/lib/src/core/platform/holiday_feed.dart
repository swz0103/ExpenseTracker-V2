import 'package:core/foundation_values.dart' show BusinessDate, HolidayCalendar;

import 'sync_job.dart';
import '../time/app_clock.dart';
import '../ledger/app_holidays.dart';
import 'holidays_kept.dart';

/// Where the exchange's days off come from.
abstract interface class HolidayPort {
  /// The days off of [year]; null while it is not announced.
  Future<HolidayCalendar?> daysOff(int year);
}

/// The next year's days off, downloaded into [kept] and given to
/// [AppHolidays]: the tables built in end with the year they were made
/// for, and a phone that is not updated would settle trades on days off.
/// Asked at most once a day, and only while a year is missing
/// ([AppHolidays.wantedOn]). A year still missing shows where a day is
/// counted without it (`settlesOn`), so a failure is told nowhere else.
final class HolidayFeed extends SyncJob {
  HolidayFeed(this.kept, {this._port, super.clock}) : super(job);

  static const job = '休市日';

  final HolidaysKept kept;

  /// None in the preview and in most tests: nothing is downloaded there.
  final HolidayPort? _port;

  /// Gives the app the years kept, then looks for the one missing.
  @override
  Future<void> refresh({bool force = false}) async {
    AppHolidays.learn(kept.days);
    final port = _port;
    final today = BusinessDate.of(AppClock.today());
    final year = AppHolidays.wantedOn(today);
    if (port == null || year == null) return;
    if (!force && kept.tried == today) return;
    await attempt(() async {
      final found = await port.daysOff(year);
      kept.keep(today, found);
      AppHolidays.learn(kept.days);
      return null;
    }, force: force);
  }
}
