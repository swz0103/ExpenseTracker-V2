import 'package:core/foundation_values.dart' show HolidayCalendar;

import '../calc/draw_period.dart';
import '../calc/period_check.dart';
import '../calc/winning_numbers.dart';

/// What 發票對獎 reads and keeps: the invoices in the book, and the
/// numbers drawn, which are the phone's own and not in the book. The app
/// answers it (`app/ledger_lottery.dart`).
abstract interface class LotteryBook {
  /// The invoices of [period] in the book, the latest first.
  List<LotteryInvoice> invoicesIn(DrawPeriod period);

  /// The numbers of [period]; null while there are none.
  WinningNumbers? numbersOf(DrawPeriod period);

  /// The earliest period there are numbers of; null with none.
  DrawPeriod? get earliest;

  /// The days off a last day to claim is moved past, as the app knows
  /// them.
  HolidayCalendar get holidays;

  /// Whether numbers can be downloaded here; not in the preview.
  bool get canFetch;

  /// A download is under way.
  bool get fetching;

  /// Why the last download did not work, in words for the person.
  String? get problem;

  /// Downloads the numbers, at most once in a while unless [force].
  Future<void> fetch({bool force = false});

  /// Keeps the [numbers] typed in for [period].
  void type(DrawPeriod period, WinningNumbers numbers);
}
