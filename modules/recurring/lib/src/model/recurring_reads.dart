import 'package:ledger_entries/model.dart' show Entry;

import 'package:ledger_entries/model/recurring.dart';

/// What the recurring module's sums read of a book: its items, the
/// bookings that settle their days and what each is worth in NT$. The
/// app implements it over its ledger (the recurring service matches the
/// bookings and converts at today's rate, one number one source); a
/// test, over a few lists (docs/adr/0013-models-take-what-they-use.md).
abstract interface class RecurringReads {
  /// Every item, in the order the book keeps them.
  List<Recurring> get items;

  /// The entry booked for each of [item]'s days that has one.
  Map<DateTime, Entry> bookedDays(Recurring item);

  /// The entry written by hand that stands for [item]'s booking of [day],
  /// when none is booked: the day is not booked again.
  Entry? byHand(Recurring item, DateTime day);

  /// What one booking of [item] is worth in NT$ at today's rate; 0 for
  /// an item kept in a currency with no rate yet ([rated]).
  int worth(Recurring item);

  /// The first day of the first month the book asks for [item]'s days
  /// in: its first month booked, else this month, or earlier when 恢復
  /// brought a day back. A day before it is not asked for (R87-1).
  DateTime firstOpen(Recurring item);

  /// Whether [item] can be counted in NT$: kept in NT$, or in a currency
  /// with a rate.
  bool rated(Recurring item);
}

/// What the pages of 定期交易 read of a book besides the sums
/// ([RecurringReads]), and the changes they make there. Booking an item
/// writes entries through the ledger, so it stays the app's: the pages
/// open the composer on [booking] and the app's form edits an item.
abstract interface class RecurringBook implements RecurringReads {
  /// The next day [item] is still to be booked on, or falls due; null
  /// when it has none.
  DateTime? nextDate(Recurring item);

  /// The running items with a day come and not booked.
  List<Recurring> get due;

  /// The running items still to come, the soonest first.
  List<Recurring> get upcoming;

  /// The entry that books [item] on [day] (the day pressed), for the
  /// composer to show before it is saved.
  Entry booking(Recurring item, {DateTime? day});

  /// The name and currency of the account [id].
  ({String name, String currency}) accountOf(String id);

  /// The icon of the category [id]: an item's mark.
  String iconOf(String id);

  /// Lets [day] of [item] go without booking it.
  void skip(Recurring item, DateTime day);

  /// Takes a day let go back (恢復).
  void unskip(Recurring item, DateTime day);

  /// Runs a paused item again (恢復).
  void resume(Recurring item);
}
