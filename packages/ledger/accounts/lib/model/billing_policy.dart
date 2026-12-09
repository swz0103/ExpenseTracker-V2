import 'package:ledger_entries/model.dart' show Entry;

import 'account.dart';

/// The closing and due day, each a day of the month, that a statement of
/// a card is billed by.
typedef BillingDays = ({int closing, int due});

/// How a card bills: the closing and due days of a statement, which
/// statement a day (an entry's) falls into, and how many instalments of a
/// purchase have been billed. A statement closes at the end of its day;
/// one is its first day, its last day and when it must be paid.
///
/// The statements, a card's page and 我的帳戶 each read the one policy
/// the app gives them, so they cannot tell a card's days apart. How a
/// purchase is split into instalments is not asked here: it is domain's
/// `installmentShares` alone, which the balances, the journal and the
/// composer all read (review 96 #4).
abstract interface class BillingPolicy {
  /// The closing and due day of [card]'s statement scheduled to close on
  /// [close], a close on the card's schedule (not the day a moved close
  /// fell on); with no [close], the days set now, which the card page's
  /// 設定 and 我的帳戶 show (review 85 #4). A change of days not joined
  /// to the statement under way leaves that one on the earlier days.
  BillingDays billingDays(Account card, {DateTime? close});

  /// The statement of [card] that [day] falls into, so an entry dated
  /// [day] is billed on it: its first day, last day and due day.
  (DateTime, DateTime, DateTime) statementOf(Account card, DateTime day);

  /// The last statement of [card] closing on or before [day].
  (DateTime, DateTime, DateTime) closedBy(Account card, DateTime day);

  /// How many instalments of [e], charged on [card], have been billed by
  /// [at].
  int billedPeriods(Account card, Entry e, DateTime at);
}
