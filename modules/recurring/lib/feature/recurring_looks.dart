import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:shell/book.dart';

import 'package:ledger_entries/model/recurring.dart';

import '../model/recurring_reads.dart';

/// The colour of 定期交易, as on 更多.
const recurringColor = Palette.orange;

/// The pages of 定期交易, by key.
abstract final class RecurringPages {
  /// 定期交易: the month's calendar, which the app also opens from
  /// elsewhere (總覽's 定期交易 block) by this key alone.
  static const main = PageKey('recurring.recurring');

  /// 管理固定項目.
  static const manage = PageKey('recurring.manage');

  /// 訂閱與固定支出.
  static const subscriptions = PageKey('recurring.subscriptions');

  /// 已暫停.
  static const paused = PageKey('recurring.paused');
}

/// What the app draws and does for the pages of 定期交易: a category's
/// glyph, a change the book may refuse, and the form that adds or
/// changes an item (the app's, as it books through the ledger).
final class RecurringLooks {
  const RecurringLooks({
    required this.glyphOf,
    required this.refusalShown,
    required this.edit,
  });

  /// The glyph of a category's icon name.
  final Glyph Function(String icon) glyphOf;

  /// Runs `command`; when the book refuses it, says why and returns false.
  final bool Function(BuildContext context, void Function() command)
  refusalShown;

  /// Adds an item (on the day `on` when given), or changes `item`, after
  /// making sure there is an account to book it to.
  final Future<void> Function(
    BuildContext context,
    BookView book, {
    Recurring? item,
    DateTime? on,
  })
  edit;
}

/// One page of 定期交易 as it is given: the book and frame ([page]), the
/// recurring reads and changes of that book ([book]) and what the app
/// draws for it ([looks]).
final class RecurringScope {
  const RecurringScope(this.page, this.book, this.looks);

  final PageContext page;
  final RecurringBook book;
  final RecurringLooks looks;

  /// The frame: back, open a page, the composer.
  ShellNav get nav => page.nav;

  DateTime get today => page.book.today;

  /// Amounts as the book shows them: in dots while hidden.
  Shown get shown => Shown(page.book.amountsHidden);

  /// Redraws on a change to the items, their bookings, their accounts
  /// and categories, and, with [market], the rates they are valued at.
  Listenable watch({bool market = false}) => page.book.watch({
    BookTopic.entries,
    BookTopic.recurring,
    BookTopic.accounts,
    BookTopic.categories,
    if (market) BookTopic.market,
  });

  /// An item's colour and mark: its category's.
  (Glyph, Color) markOf(Recurring item) {
    final c = book.categoryOf(item.category);
    return (looks.glyphOf(c.icon), shownColor(Color(c.color)));
  }

  /// [item]'s amount in its account's currency, or dots while hidden.
  String amountOf(Recurring item) => shown.orDots(
    amountIn(item.amount, book.accountOf(item.account).currency),
  );

  /// What a screen reader says for [item]'s amount.
  String spokenOf(Recurring item) => shown.spoken(
    item.amount,
    currency: book.accountOf(item.account).currency,
    sense: item.income ? AmountSense.income : AmountSense.spending,
  );

  /// Opens the app's form on [item], or a new one (on [on]).
  Future<void> edit(BuildContext context, {Recurring? item, DateTime? on}) =>
      looks.edit(context, page.book, item: item, on: on);
}
