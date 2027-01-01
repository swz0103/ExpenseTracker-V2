import 'package:core/foundation_values.dart'
    show BusinessDate, BusinessDayAnswer;
import 'package:domain/credit_cards.dart' show CardBillStatus, cardBillStatus;
import 'package:ledger_accounts/billing.dart' show BillingPolicy;

import '../app_holidays.dart';
import '../cache/query_cache.dart';
import 'tracked_readers.dart';
import '../cache/topic.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/entry_repository.dart';

import 'package:core/time/utc_days.dart' show monthStart;
import 'package:ledger_entries/rules.dart' show maxInstallments;

import 'balance_service.dart';

import 'dart:math';

/// Card statements: what has been billed, what is due and what is not
/// billed yet. A statement closes at the end of its day.
final class StatementService {
  StatementService({
    required EntryReader entries,
    required AccountReader accounts,
    required BalanceService balanceService,
    required this.billing,
    required this._cache,
    required this._today,
  }) : _balances = balanceService,
       _entries = TrackedEntryReader(entries, _cache),
       _accounts = TrackedAccountReader(accounts, _cache);

  final EntryReader _entries;
  final AccountReader _accounts;
  final BalanceService _balances;
  final QueryCache _cache;

  /// How a card bills: the one policy a card's page and 帳戶 read too.
  final BillingPolicy billing;
  final DateTime Function() _today;

  /// The card comes in as an argument: its own changes are not read, so
  /// every answer about a card rests on the accounts as well.
  static const _cardTopics = {Topic.accounts};

  /// How many instalments of [e] have been billed by [at].
  int billedPeriods(Entry e, DateTime at) =>
      billing.billedPeriods(_accounts.resolve(e.account), e, at);

  /// The last day whose statement closes are behind: a statement closes
  /// at the end of its day, so one closing today is still open.
  DateTime get closedBy => _today().subtract(const Duration(days: 1));

  /// The last closed statement of [card]: its first and last day and when
  /// it must be paid.
  (DateTime, DateTime, DateTime) statement(Account card) => _cache.remember(
    ('statement', card.id, closedBy),
    () => billing.closedBy(card, closedBy),
    reads: _cardTopics,
  );

  /// Where the last statement of [card] stands today, as
  /// [cardBillStatus] decides it: the one answer every screen shows.
  CardBillStatus billStatus(Account card) {
    final (_, _, due) = statement(card);
    final today = _today();
    return cardBillStatus(
      owed: statementDue(card),
      dueOn: BusinessDate.of(due),
      payBy: payByOf(due).value,
      today: BusinessDate.of(today),
    );
  }

  /// What is still to pay on the last statement of [card]: what it owed
  /// when the statement closed, less what was paid in since and by
  /// today: a 預定 payment pays the bill only once its day comes.
  int statementDue(Account card) => _cache.remember(
    ('due', card.id, closedBy, _today()),
    () => _statementDue(card),
    reads: _cardTopics,
  );

  int _statementDue(Account card) =>
      max(0, owedFromClose(card) - openedSince(card));

  /// What of [card]'s opening debt its last statement did not bill
  /// ([Account.openedAfter]): on the next one, as a purchase since is.
  int openedSince(Account card) => card.openedAfter(statement(card).$2);

  /// What is spent on [card] toward its next statement: each of
  /// [unbilled] as of its own day, beside [openedSince]. A refund of a
  /// purchase in instalments gives back what it cancelled then, not the
  /// shrinking of an instalment billed on a later close, such as today's
  /// on a closing day.
  int spentSince(Account card) => _cache.remember(
    ('since', card.id, closedBy, _today()),
    () => unbilled(card).fold(
      openedSince(card),
      (sum, e) => sum - _balances.effect(e, card.id, at: e.date),
    ),
    reads: _cardTopics,
  );

  /// What [card]'s next statement asks so far beside what its last still
  /// does: all it owes today less [statementDue], with the instalments
  /// the next close bills. Below nothing when more was paid or refunded
  /// than spent.
  int notBilled(Account card) => _cache.remember(
    ('not billed', card.id, closedBy, _today()),
    () => instalmentsOn(card).fold(
      -_balances.balance(card.id) - statementDue(card),
      // Closing today: today's balance holds its instalments already.
      nextClose(card) == _today()
          ? (sum, _) => sum
          : (sum, e) => sum + _balances.nextBilled(e),
    ),
    reads: _cardTopics,
  );

  /// What was paid on [card] beyond what its last statement asked: taken
  /// off the next one.
  int overpaid(Account card) => max(0, openedSince(card) - owedFromClose(card));

  /// The day [card]'s cycle under way closes, as it may have been moved:
  /// the cycle that starts the day after the last close. Never found by
  /// stepping that day a month on (a close held to 28 February would step
  /// to a day before the real next close).
  DateTime nextClose(Account card) => billing
      .statementOf(card, statement(card).$2.add(const Duration(days: 1)))
      .$2;

  /// What [card] owed when its last statement closed, every part of its
  /// opening with it, less what was paid in since and by today; below
  /// nothing when more was paid.
  int owedFromClose(Account card) {
    final (_, end, _) = statement(card);
    var paid = 0;
    for (final e in countedOn(_after(card, end), _today())) {
      if (e.type == EntryType.transfer &&
          e.to == card.id &&
          e.date.isAfter(end)) {
        paid += e.arrived;
      }
    }
    return -_balances.balance(card.id, until: end) - paid;
  }

  /// Purchases on [card] since its last statement closed, and the
  /// refunds and rewards credited against them, that count today
  /// ([countsOn]): a 預定 purchase joins on its day.
  List<Entry> unbilled(Account card) => _cache.remember(
    ('unbilled', card.id, closedBy, _today()),
    () => _unbilled(card),
    reads: _cardTopics,
  );

  List<Entry> _unbilled(Account card) {
    final (_, end, _) = statement(card);
    // A transfer paid from the card (a top-up, a cash advance) is on the
    // next statement as a purchase is; one paying the
    // card in is the payer's, never the card's own.
    bool posted(Entry e) => switch (e.type) {
      EntryType.income || EntryType.transfer => true,
      EntryType.expense => e.installments < 2,
      _ => false,
    };
    // In the order written before the sort, as a pass over the book
    // found them.
    return _entries.written([
      for (final e in countedOn(_after(card, end), _today()))
        if (e.account == card.id && posted(e)) e,
    ])..sort((a, b) => b.date.compareTo(a.date));
  }

  /// The entries paid from or into [card] after [end]: from the index
  /// the entries keep by account, the days before found by a search.
  List<Entry> _after(Account card, DateTime end) =>
      // Exception to as-of-today: each caller takes them through countedOn.
      entriesAfter(_entries.ofAccount(card.id), end);

  /// The months after a purchase in instalments by which its last one is
  /// billed, past its count: the first is billed at the first close
  /// after it (a month and a moved close at most), and a change of
  /// closing day stretches one cycle.
  static const _billedWithin = 3;

  /// Purchases on [card] still being paid in instalments, of those that
  /// count today: a 預定 purchase is paid in nothing yet, one its refunds
  /// settled is paid.
  List<Entry> instalmentsOn(Account card) => _cache.remember(
    reads: _cardTopics,
    ('instalments', card.id, closedBy, _today()),
    // In the order written, as a pass over the book found them.
    // Only purchases recent enough to have one still to bill: the walk
    // starts at the oldest that could.
    () => _entries.written([
      for (final e in countedOn(
        _after(card, monthStart(closedBy, -maxInstallments - _billedWithin)),
        _today(),
      ))
        if (e.account == card.id &&
            e.installments > 1 &&
            monthStart(
              e.date,
              e.installments + _billedWithin,
            ).isAfter(closedBy) &&
            _balances.stillToBill(e) > 0)
          e,
    ]),
  );
}

/// When a statement due on [due] can be paid by: [due], or the next
/// business day on Taiwan's calendar when it falls on a day off (banks
/// take payment then without a late fee). Late is counted from here.
BusinessDayAnswer<BusinessDate> payByOf(DateTime due) =>
    AppHolidays.office.onOrAfter(BusinessDate.of(due));

/// The entries of [byDate], a list in date order such as
/// `EntryReader.ofAccount`, dated after [end]: the days before found by
/// a search, not walked one at a time.
List<Entry> entriesAfter(List<Entry> byDate, DateTime end) {
  var low = 0;
  var high = byDate.length;
  while (low < high) {
    final middle = (low + high) >> 1;
    if (byDate[middle].date.isAfter(end)) {
      high = middle;
    } else {
      low = middle + 1;
    }
  }
  return byDate.sublist(low);
}
