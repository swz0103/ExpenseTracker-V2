import 'dart:math' show max;

import 'package:core/foundation_values.dart' show Currency;
import 'package:core/time/utc_days.dart' show dayOf;
import 'package:core/money/amount_parser.dart'
    show maxAmountUnits, maxMinorUnits;

import '../model/account_kind.dart';
import '../model/entry.dart';
import '../model/planned.dart';
import 'issues.dart';

/// The most monthly instalments a card purchase may be paid in.
const maxInstallments = 60;

/// The largest amount kept in [currency], in its smallest unit: the
/// app's one limit (core's `maxMinorUnits`), cents for US$.
int maxAmountOf(String currency) => maxMinorUnits(Currency.scaleOf(currency));

/// The largest amount kept in any currency the app offers, in its
/// smallest unit: what a record read back, whose account's currency is
/// not at hand, may hold at most ([maxAmountOf] of the currency with the
/// most decimals).
final int maxAmountAnyCurrency = Currency.supported
    .map(maxAmountOf)
    .reduce(max);

/// The most shares one entry may trade or change: shares are typed on
/// the keypad of whole amounts, so core's [maxAmountUnits].
const maxShares = maxAmountUnits;

/// What the rules need to know of the book around an entry, gathered by
/// whoever asks: the accounts it names, the shares and refund it touches,
/// and the paying account's balance once it is kept.
final class EntryFacts {
  const EntryFacts({
    required this.account,
    this.to,
    this.heldBefore,
    this.oversells = false,
    this.refunded,
    this.balanceAfter,
    this.today,
    this.settlesThrough,
    this.heldOn,
  });

  /// The account the entry is paid from or into; null when the book has
  /// none of that id.
  final AccountFacts? account;

  /// A transfer's receiving account; null when it names none, or one the
  /// book does not have.
  final AccountFacts? to;

  /// For a reduction, the shares of its stock held before it; null when
  /// the shares are checked otherwise, as by replaying the trades.
  final int? heldBefore;

  /// Whether, with the entry kept, a sale or reduction would take more
  /// shares than are held by then.
  final bool oversells;

  /// The spending a refund gives back, when the book has it.
  final RefundFacts? refunded;

  /// The paying account's balance once the entry is kept, today; null
  /// when not worked out.
  final int? balanceAfter;

  /// The day the entry is written on, for how far ahead it may be dated
  /// (D25); null leaves its day unchecked, as for a record read back.
  final DateTime? today;

  /// For the transfer that settles an account before it is archived: the
  /// day of that account's last entry, however far ahead (D120). The one
  /// exemption from how far ahead an entry may be dated (D121): a
  /// settlement may be dated through this day, beyond [latestEntryDay],
  /// so that an account with an entry dated beyond it can still be
  /// settled and archived. Null for every other entry.
  final DateTime? settlesThrough;

  /// The day the book already holds the entry on: the date of the entry
  /// it replaces, or its own when it comes back from the trash or an
  /// undo. An entry that keeps that day is not refused for how far ahead
  /// it is dated, as the settlement [settlesThrough] lets in, edited or
  /// restored later (review 38 1); a changed day is judged as new. Null
  /// for a new entry.
  final DateTime? heldOn;
}

/// What a refund needs of the spending it gives back.
final class RefundFacts {
  const RefundFacts({
    required this.account,
    required this.kind,
    required this.left,
    this.currency = homeCode,
    this.own = 0,
    this.spentOn,
  });

  /// The account the spending was paid from, its kind and its currency.
  final String account;
  final AccountKind kind;
  final String currency;

  /// What is left of it to refund, besides this refund.
  final int left;

  /// What the refund being changed already gave back, which counts as
  /// left for its new amount.
  final int own;

  /// The day of the spending, which a refund may not come before
  /// ([RefundBeforeSpending], review 63 #1). Null when the refund keeps
  /// the day it already had, so an older one dated earlier still edits.
  final DateTime? spentOn;
}

/// Everything the ledger has to say about keeping [e]: errors, which
/// refuse it, first in the order a form asks for its fields, then
/// warnings.
List<RecordIssue> entryIssues(Entry e, EntryFacts facts) {
  final found = <RecordIssue>[];
  final from = facts.account;
  final currency = from?.currency ?? homeCode;
  final trade = e.type == EntryType.buy || e.type == EntryType.sell;
  final stock = e.type == EntryType.dividend && e.shares != 0;
  final transfer = e.type == EntryType.transfer;
  final cash = e.type == EntryType.expense || e.type == EntryType.income;
  final to = transfer ? facts.to : null;

  if (!_isMidnight(e.date)) found.add(const DateNotMidnight());
  final today = facts.today;
  final settles = facts.settlesThrough;
  final settlementInReach =
      transfer && settles != null && !e.date.isAfter(settles);
  final keepsItsDay = facts.heldOn?.isAtSameMomentAs(e.date) ?? false;
  if (today != null &&
      e.date.isAfter(latestEntryDay(today)) &&
      !settlementInReach &&
      !keepsItsDay) {
    found.add(const DateTooFarAhead(maxDaysAhead));
  } else if (today != null && e.isInvestment && isPlanned(e, today)) {
    found.add(const InvestmentPlanned());
  }
  if (e.amount <= 0 && !stock) found.add(MissingAmount(trade: trade));
  if (e.amount > maxAmountOf(currency)) {
    found.add(AmountTooLarge(maxAmountOf(currency)));
  } else if (_amountsOf(e).any((amount) => amount > maxAmountAnyCurrency)) {
    // A charge, a worth at home or an amount received beyond what any
    // currency keeps, as a record read back is refused for.
    found.add(AmountTooLarge(maxAmountAnyCurrency));
  }
  if (e.fee < 0 || e.tax < 0) found.add(const NegativeCharge());
  if (from == null) found.add(const UnknownAccount());
  if (transfer && e.account == e.to) {
    found.add(const SameAccountTransfer());
  } else if (transfer && to == null) {
    found.add(const MissingDestination());
  }
  if (cash && currency != homeCode && e.home == null) {
    found.add(const MissingHomeAmount());
  }
  if (transfer && from?.kind == AccountKind.card) {
    found.add(const CardTransferOut());
  }
  if (transfer && e.fee > 0 && currency != homeCode) {
    found.add(const ForeignTransferFee());
  }
  if (to != null && to.kind == AccountKind.card && e.fee > 0) {
    found.add(const CardPaymentFee());
  }
  if (to != null && to.currency != currency && e.received == null) {
    found.add(const MissingReceivedAmount());
  }
  if (to != null && currency != homeCode && to.kind == AccountKind.card) {
    found.add(const ForeignCardPayment());
  }
  if (e.isInvestment && currency != homeCode) {
    found.add(const ForeignInvestment());
  }
  if (e.isInvestment && (from?.kind.isDebt ?? false)) {
    found.add(const InvestmentFromDebt());
  }
  final held = facts.heldBefore;
  if (e.isReduction && held != null && -e.shares > held) {
    found.add(ReductionExceedsHolding(held));
  }
  if (e.type == EntryType.dividend && !e.isReduction && e.tax > e.amount) {
    found.add(const TaxExceedsDividend());
  }
  if (e.isInvestment && e.holding == null) found.add(const MissingHolding());
  if (trade && e.shares <= 0) found.add(const MissingShares());
  if (e.shares.abs() > maxShares) found.add(const SharesTooLarge(maxShares));
  if (e.dayTrade && e.type != EntryType.sell) {
    found.add(const DayTradeNotSale());
  }
  if ((e.type == EntryType.sell || e.isReduction) && facts.oversells) {
    found.add(const SaleExceedsHolding());
  }
  final refunded = facts.refunded;
  // As the composer offers it: a refund goes back in the spending's
  // currency, and card spending back to the card it was paid with.
  if (refunded != null && from != null && from.currency != refunded.currency) {
    found.add(const RefundOtherCurrency());
  } else if (refunded != null &&
      refunded.kind == AccountKind.card &&
      e.account != refunded.account) {
    found.add(const RefundToOtherAccount());
  }
  if (refunded != null && e.amount > refunded.left + refunded.own) {
    found.add(RefundExceedsRemaining(refunded.left));
  }
  final spentOn = refunded?.spentOn;
  if (spentOn != null && dayOf(e.date).isBefore(dayOf(spentOn))) {
    found.add(const RefundBeforeSpending());
  }
  found.addAll(_splitIssues(e));
  if (e.installments < 0 || e.installments > maxInstallments) {
    found.add(const InstallmentsOutOfRange(maxInstallments));
  }
  if (e.installments > 1 &&
      (e.type != EntryType.expense || from?.kind != AccountKind.card)) {
    found.add(const InstallmentsOffCard());
  }
  final after = facts.balanceAfter;
  if (e.type == EntryType.buy &&
      after != null &&
      after < 0 &&
      !(from?.kind.isDebt ?? false)) {
    found.add(NegativeBalanceAfter(after));
  }
  return found;
}

/// What a record read back from elsewhere, such as a backup, must be
/// before the ledger can work with it at all, whatever the book around
/// it: the rules of [entryIssues] that need no facts and that no version
/// of the app ever let through. An old record that a newer rule would
/// refuse on writing still reads.
List<RecordIssue> entryShapeIssues(Entry e) => [
  if (!_isMidnight(e.date)) const DateNotMidnight(),
  if (e.amount < 0) const MissingAmount(trade: false),
  if (_amountsOf(e).any((amount) => amount > maxAmountAnyCurrency))
    AmountTooLarge(maxAmountAnyCurrency),
  if (e.fee < 0 || e.tax < 0) const NegativeCharge(),
  if (e.type == EntryType.transfer && (e.to ?? '').isEmpty)
    const MissingDestination(),
  // A sale of fewer than no shares would put shares back; a purchase of
  // fewer, take them away. Neither was ever written.
  if ((e.type == EntryType.buy || e.type == EntryType.sell) && e.shares < 0)
    const MissingShares(),
  if (e.shares.abs() > maxShares) const SharesTooLarge(maxShares),
  if (e.installments < 0 || e.installments > maxInstallments)
    const InstallmentsOutOfRange(maxInstallments),
];

/// Every amount [e] holds: its own, its charges, what it is worth at home
/// and what arrived, and each part of its split.
Iterable<int> _amountsOf(Entry e) => [
  e.amount,
  e.fee,
  e.tax,
  ?e.home,
  ?e.received,
  for (final (_, amount) in e.parts) amount,
];

/// A split's parts: each more than nothing, together the amount.
List<RecordIssue> _splitIssues(Entry e) {
  if (e.parts.isEmpty) return const [];
  var total = 0;
  var positive = true;
  for (final (_, amount) in e.parts) {
    total += amount;
    if (amount <= 0) positive = false;
  }
  return [
    if (!positive) const SplitPartNotPositive(),
    if (total != e.amount) SplitTotalMismatch(e.amount - total),
  ];
}

bool _isMidnight(DateTime d) =>
    d.isUtc &&
    d.hour == 0 &&
    d.minute == 0 &&
    d.second == 0 &&
    d.millisecond == 0 &&
    d.microsecond == 0;
