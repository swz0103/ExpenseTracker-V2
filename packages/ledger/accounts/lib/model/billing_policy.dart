import 'package:ledger_entries/model.dart' show Entry;

import 'account.dart';

/// The closing and due day, each a day of the month, that a statement of
/// a card is billed by.
typedef BillingDays = ({int closing, int due});

/// How a card bills: the closing and due days of a statement, which
/// statement a day (an entry's) falls into, and how a purchase in
/// instalments is split and billed. A statement closes at the end of its
/// day; one is its first day, its last day and when it must be paid.
///
/// The statements, a card's page and 我的帳戶 each read the one policy
/// the app gives them, so they cannot tell a card's days apart.
abstract interface class BillingPolicy {
  /// The closing and due day of [card]'s statement scheduled to close on
  /// [close]; with no [close], of the statement under way: the days set
  /// now, as a change of days takes effect from the next close.
  BillingDays billingDays(Account card, {DateTime? close});

  /// The statement of [card] that [day] falls into, so an entry dated
  /// [day] is billed on it: its first day, last day and due day.
  (DateTime, DateTime, DateTime) statementOf(Account card, DateTime day);

  /// The last statement of [card] closing on or before [day].
  (DateTime, DateTime, DateTime) closedBy(Account card, DateTime day);

  /// What each period bills of [total] paid in [count] instalments, in
  /// order; all of it at once below two.
  List<int> instalments(int total, int count);

  /// How many instalments of [e], charged on [card], have been billed by
  /// [at].
  int billedPeriods(Account card, Entry e, DateTime at);

  /// How much of [e], charged on [card], has reached its statements by
  /// [at]: all of it, or the instalments billed so far.
  int billed(Account card, Entry e, DateTime at);
}
