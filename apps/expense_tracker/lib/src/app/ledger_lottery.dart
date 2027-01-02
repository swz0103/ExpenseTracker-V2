import 'package:core/foundation_values.dart' show HolidayCalendar;
import 'package:flutter/foundation.dart' show Listenable;
import 'package:ledger_lottery/ledger_lottery.dart';

import '../core/ledger/app_holidays.dart';
import '../core/ledger/ledger.dart';
import '../features/lottery/model/lottery_feed.dart';
import '../features/lottery/model/lottery_numbers.dart';

/// The book as 發票對獎 reads it ([LotteryBook]): the invoices of the app's
/// [ledger], and the numbers kept on this phone with their download
/// ([feed]).
final class LedgerLottery implements LotteryBook {
  LedgerLottery(this.ledger, this.feed);

  final Ledger ledger;
  final LotteryFeed feed;

  /// Tells when the numbers change, or a download starts or ends.
  late final Listenable changes = Listenable.merge([
    feed,
    feed.numbers.watch(const {LotteryTopic.numbers}),
  ]);

  @override
  List<LotteryInvoice> invoicesIn(DrawPeriod period) =>
      lotteryInvoices(ledger.entries, period, ledger.today);

  @override
  WinningNumbers? numbersOf(DrawPeriod period) => feed.numbers[period];

  @override
  DrawPeriod? get earliest => feed.numbers.earliest;

  @override
  HolidayCalendar get holidays => AppHolidays.office;

  @override
  bool get canFetch => feed.canFetch;

  @override
  bool get fetching => feed.busy;

  @override
  String? get problem => feed.problem;

  @override
  Future<void> fetch({bool force = false}) => feed.refresh(force: force);

  @override
  void type(DrawPeriod period, WinningNumbers numbers) =>
      feed.numbers.keep({period: numbers});
}
