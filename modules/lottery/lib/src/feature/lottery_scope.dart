import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:flutter/foundation.dart' show Listenable;
import 'package:shell/book.dart';

import '../calc/draw_period.dart';
import '../calc/period_check.dart';
import '../model/lottery_book.dart';

/// The lottery module's pages.
abstract final class LotteryPages {
  /// 發票對獎.
  static const lottery = PageKey('lottery.lottery');
}

/// 發票對獎 as it is given: the book and frame ([page]), the invoices and
/// numbers of that book ([book]), and what tells when the numbers change
/// or a download starts or ends ([changes]).
final class LotteryScope {
  const LotteryScope(this.page, this.book, this.changes);

  final PageContext page;
  final LotteryBook book;
  final Listenable changes;

  ShellNav get nav => page.nav;
  DateTime get today => page.book.today;

  Shown get _shown => Shown(page.book.amountsHidden);

  /// [value] as an amount is written, dots while amounts are hidden.
  String money(int value) => _shown.money(value);

  /// [value] as a screen reader says it.
  String spoken(int value) => _shown.spoken(value, sense: AmountSense.plain);

  /// The last day a prize of [period] is paid out, and how many days are
  /// left to it, null once it is over.
  DateTime claimUntil(DrawPeriod period) => period.claimUntil(book.holidays);
  int? claimDaysLeft(DrawPeriod period) =>
      period.claimDaysLeft(today, book.holidays);

  /// The invoices of [period] held against its numbers.
  PeriodCheck checkOf(DrawPeriod period) =>
      PeriodCheck(period, book.invoicesIn(period), book.numbersOf(period));
}
