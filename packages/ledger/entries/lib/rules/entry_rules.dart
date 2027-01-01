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

  /// The day the entry is written on, for how far ahead it may be dated;
  /// null leaves its day unchecked, as for a record read back.
  final DateTime? today;

  /// For the transfer that settles an account before it is archived: the
  /// day of that account's last entry, however far ahead. The one
  /// exemption from how far ahead an entry may be dated: a
  /// settlement may be dated through this day, beyond [latestEntryDay],
  /// so that an account with an entry dated beyond it can still be
  /// settled and archived. Null for every other entry.
  final DateTime? settlesThrough;

  /// The day the book already holds the entry on: the date of the entry
  /// it replaces, or its own when it comes back from the trash or an
  /// undo. An entry that keeps that day is not refused for how far ahead
  /// it is dated, as the settlement [settlesThrough] lets in, edited or
  /// restored later; a changed day is judged as new. Null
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
  /// ([RefundBeforeSpending]). Null when the refund keeps
  /// the day it already had, so an older one dated earlier still edits.
  final DateTime? spentOn;
}

/// Everything the ledger has to say about keeping [e]: errors, which
/// refuse it, first in the order a form asks for its fields, then
/// warnings.
List<RecordIssue> entryIssues(Entry e, EntryFacts facts) => [
  ..._dateIssues(e, facts),
  ..._amountIssues(e, facts),
  if (facts.account == null) const UnknownAccount(),
  if (e.type == EntryType.transfer) ..._transferIssues(e, facts),
  if (e.type == EntryType.expense || e.type == EntryType.income)
    if (_currencyOf(facts) != homeCode && e.home == null)
      const MissingHomeAmount(),
  if (e.isInvestment) ..._investmentIssues(e, facts),
  ..._sharesIssues(e, facts),
  if (facts.refunded case final refunded?)
    ..._refundIssues(e, facts.account, refunded),
  ..._splitIssues(e),
  ..._installmentIssues(e, facts.account),
  if (e.type == EntryType.buy) ..._balanceIssues(facts),
];

String _currencyOf(EntryFacts facts) => facts.account?.currency ?? homeCode;

/// A trade of shares: bought or sold, as a dividend's are not.
bool _isTrade(Entry e) => e.type == EntryType.buy || e.type == EntryType.sell;

/// The day of [e]: a whole one, and within reach of today.
List<RecordIssue> _dateIssues(Entry e, EntryFacts facts) {
  final today = facts.today;
  return [
    if (!_isMidnight(e.date)) const DateNotMidnight(),
    if (today != null)
      if (e.date.isAfter(latestEntryDay(today)) && !_mayBeFarAhead(e, facts))
        const DateTooFarAhead(maxDaysAhead)
      else if (e.isInvestment && isPlanned(e, today))
        const InvestmentPlanned(),
  ];
}

/// Whether [e] may be dated beyond [latestEntryDay]: the settlement of an
/// account through the day of its last entry
/// ([EntryFacts.settlesThrough]), or an entry that keeps the day the book
/// holds it on ([EntryFacts.heldOn]).
bool _mayBeFarAhead(Entry e, EntryFacts facts) {
  final settles = facts.settlesThrough;
  return (facts.heldOn?.isAtSameMomentAs(e.date) ?? false) ||
      e.type == EntryType.transfer &&
          settles != null &&
          !e.date.isAfter(settles);
}

/// The amount of [e], none too large, and its charges.
List<RecordIssue> _amountIssues(Entry e, EntryFacts facts) {
  final most = maxAmountOf(_currencyOf(facts));
  // Shares given or taken back for nothing.
  final stock = e.type == EntryType.dividend && e.shares != 0;
  return [
    if (e.amount <= 0 && !stock) MissingAmount(trade: _isTrade(e)),
    if (e.amount > most)
      AmountTooLarge(most)
    // A charge, a worth at home or an amount received beyond what any
    // currency keeps, as a record read back is refused for.
    else if (_amountsOf(e).any((amount) => amount > maxAmountAnyCurrency))
      AmountTooLarge(maxAmountAnyCurrency),
    if (e.fee < 0 || e.tax < 0) const NegativeCharge(),
  ];
}

/// Where the transfer [e] goes, and what the accounts at both ends allow.
List<RecordIssue> _transferIssues(Entry e, EntryFacts facts) {
  final to = facts.to;
  final foreign = _currencyOf(facts) != homeCode;
  final toCard = to?.kind == AccountKind.card;
  return [
    if (e.account == e.to)
      const SameAccountTransfer()
    else if (to == null)
      const MissingDestination(),
    if (facts.account?.kind == AccountKind.card) const CardTransferOut(),
    if (e.fee > 0 && foreign) const ForeignTransferFee(),
    if (e.fee > 0 && toCard) const CardPaymentFee(),
    if (to != null && to.currency != _currencyOf(facts) && e.received == null)
      const MissingReceivedAmount(),
    if (foreign && toCard) const ForeignCardPayment(),
  ];
}

/// The account of the investment [e], what a reduction and a dividend
/// take, and which holding it is of.
List<RecordIssue> _investmentIssues(Entry e, EntryFacts facts) {
  final held = facts.heldBefore;
  return [
    if (_currencyOf(facts) != homeCode) const ForeignInvestment(),
    if (facts.account?.kind.isDebt ?? false) const InvestmentFromDebt(),
    if (e.isReduction && held != null && -e.shares > held)
      ReductionExceedsHolding(held),
    if (e.type == EntryType.dividend && !e.isReduction && e.tax > e.amount)
      const TaxExceedsDividend(),
    if (e.holding == null) const MissingHolding(),
  ];
}

/// The shares of [e]: some for a trade, no more than may be kept or, for
/// a sale or a reduction, than are held.
List<RecordIssue> _sharesIssues(Entry e, EntryFacts facts) => [
  if (_isTrade(e) && e.shares <= 0) const MissingShares(),
  if (e.shares.abs() > maxShares) const SharesTooLarge(maxShares),
  if (e.dayTrade && e.type != EntryType.sell) const DayTradeNotSale(),
  if ((e.type == EntryType.sell || e.isReduction) && facts.oversells)
    const SaleExceedsHolding(),
];

/// The refund [e] of [refunded] into [account]. As the composer offers
/// it: a refund goes back in the spending's currency, and card spending
/// back to the card it was paid with.
List<RecordIssue> _refundIssues(
  Entry e,
  AccountFacts? account,
  RefundFacts refunded,
) {
  final spentOn = refunded.spentOn;
  return [
    if (account != null && account.currency != refunded.currency)
      const RefundOtherCurrency()
    else if (refunded.kind == AccountKind.card && e.account != refunded.account)
      const RefundToOtherAccount(),
    if (refunded.left + refunded.own case final most when e.amount > most)
      RefundExceedsRemaining(most, currency: refunded.currency),
    if (spentOn != null && dayOf(e.date).isBefore(dayOf(spentOn)))
      const RefundBeforeSpending(),
  ];
}

/// How many instalments [e] is paid in: a number the ledger keeps, and
/// for card spending alone.
List<RecordIssue> _installmentIssues(Entry e, AccountFacts? account) => [
  if (e.installments < 0 || e.installments > maxInstallments)
    const InstallmentsOutOfRange(maxInstallments),
  if (e.installments > 1 &&
      (e.type != EntryType.expense || account?.kind != AccountKind.card))
    const InstallmentsOffCard(),
];

/// A purchase that takes its account below nothing, one that owes by
/// nature aside: a warning.
List<RecordIssue> _balanceIssues(EntryFacts facts) => [
  if (facts.balanceAfter case final after?)
    if (after < 0 && !(facts.account?.kind.isDebt ?? false))
      NegativeBalanceAfter(after),
];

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
