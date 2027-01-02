import '../model/account_kind.dart';
import '../model/capture.dart';
import '../model/goal.dart';
import 'entry_rules.dart' show maxAmountAnyCurrency, maxAmountOf, maxShares;
import 'issues.dart';

/// The highest yearly rate a loan is kept at, in hundredths of a
/// percent: 100%. A rate above it is taken for a typo and refused,
/// not kept as no rate; the loans module's `rateOf` reads a
/// typed rate up to it.
const maxLoanRate = 10000;

/// Why a recurring item of these fields cannot be kept: an amount of
/// nothing, an interval that would never move its dates on, a day no
/// month has, an end before its start. [amount] is in the smallest unit
/// of its account's [currency], and no more than an entry of it may be
/// ([maxAmountOf]), so every one it books can be kept; any currency's
/// most when none is given.
List<RecordIssue> recurringIssues({
  required int amount,
  required int every,
  required int day,
  DateTime? start,
  DateTime? end,
  String? currency,
}) => [
  if (amount <= 0) const MissingAmount(trade: false),
  if (amount > _mostIn(currency)) AmountTooLarge(_mostIn(currency)),
  ...recurringShapeIssues(every: every, day: day),
  if (start != null && end != null && end.isBefore(start))
    const EndsBeforeStart(),
];

/// What a recurring item read back from elsewhere, such as a backup, must
/// be for its dates to be worked out at all: an interval of at least one
/// and a day of the month, and an amount from nothing to the most kept. An amount of
/// nothing, which only stops it being booked, and an end before its
/// start, which only ends it, still read.
List<RecordIssue> recurringShapeIssues({
  int amount = 0,
  required int every,
  required int day,
}) => [
  if (amount < 0) const MissingAmount(trade: false),
  if (amount > maxAmountAnyCurrency) AmountTooLarge(maxAmountAnyCurrency),
  if (every < 1) const IntervalTooSmall(),
  if (day < 1 || day > 31) const DayOutOfRange(),
];

/// Why an account of these fields cannot be kept: no name, a card's days
/// outside the month, a credit limit or a loan's [loanRate] below
/// nothing, a loan's rate above 100%. A form that does not ask for the name passes none.
/// A credit limit is no more than an amount of the account's [currency]
/// may be ([maxAmountOf]).
List<RecordIssue> accountIssues({
  String? name,
  int? closingDay,
  int? dueDay,
  int? limit,
  int? loanRate,
  String? currency,
}) => [
  if (name != null && name.trim().isEmpty) const BlankName(),
  ...accountShapeIssues(
    closingDay: closingDay,
    dueDay: dueDay,
    limit: limit,
    loanRate: loanRate,
    currency: currency,
  ),
];

/// [accountIssues] less the name: what an account read back from
/// elsewhere must be. Its [opening] balance, when given, may be below
/// nothing (a debt), but no further from it than the most kept. A loan's
/// [loanRate] (hundredths of a percent a year) is never below nothing
///  nor above [maxLoanRate], which is taken for a typo.
/// The most is that of the account's [currency] when given (as it is
/// written), else any currency's (a record read back).
List<RecordIssue> accountShapeIssues({
  int? closingDay,
  int? dueDay,
  int? limit,
  int? opening,
  int? loanRate,
  String? currency,
}) => [
  if (closingDay != null && (closingDay < 1 || closingDay > 31))
    const ClosingDayOutOfRange(),
  if (dueDay != null && (dueDay < 1 || dueDay > 31)) const DueDayOutOfRange(),
  if (limit != null && limit < 0) const NegativeCreditLimit(),
  if (loanRate != null && loanRate < 0) const NegativeLoanRate(),
  if (loanRate != null && loanRate > maxLoanRate)
    const LoanRateTooHigh(maxLoanRate),
  if ((limit != null && limit > _mostIn(currency)) ||
      (opening != null && opening.abs() > _mostIn(currency)))
    AmountTooLarge(_mostIn(currency)),
];

/// Whether [price] can be one; none said is as good.
bool _isPrice(double? price) =>
    price == null || (price > 0 && price < double.infinity);

/// The most an amount in [currency] may be, in its smallest unit; any
/// currency's for none, as a record read back is checked.
int _mostIn(String? currency) =>
    currency == null ? maxAmountAnyCurrency : maxAmountOf(currency);

/// Why an account of [kind] whose [balance] is that today cannot be
/// archived: a person who still owes money, or is owed it.
List<RecordIssue> archiveIssues({
  required AccountKind kind,
  required int balance,
}) => [
  if (kind == AccountKind.receivable && balance != 0) const ArchivedOwing(),
];

/// Why a budget of [limit] warning at [warning] percent cannot be kept.
/// The limit is no more than an amount of [currency] may be, the
/// currency a budget's spending is counted in when one is set (the
/// book's home currency); any currency's when none is, as a budget read
/// back is checked.
List<RecordIssue> budgetIssues({
  required int limit,
  required int warning,
  String? currency,
}) => [
  if (limit < 0) const NegativeBudgetLimit(),
  if (limit > _mostIn(currency)) AmountTooLarge(_mostIn(currency)),
  if (warning < 1 || warning > 100) const WarningOutOfRange(),
];

/// Why a savings goal named [name] cannot be kept: its [name] blank, or
/// what [goalShapeIssues] finds.
List<RecordIssue> goalIssues(Goal goal, {String? currency}) => [
  if (goal.name.trim().isEmpty) const BlankGoalName(),
  ...goalShapeIssues(goal, currency: currency),
];

/// [goalIssues] less the name: what a goal read back must be. Its target
/// is above nothing and no more than an amount of [currency] may be (any
/// currency's when none is given, as a record read back is checked); its
/// month is not before the one it was set in; and it never holds less
/// than nothing, on any day.
List<RecordIssue> goalShapeIssues(Goal goal, {String? currency}) {
  final most = _mostIn(currency);
  var held = goal.opening;
  var least = held;
  var largest = held;
  for (final put in goal.puts) {
    held += put.amount;
    if (held < least) least = held;
    if (held > largest) largest = held;
  }
  final due = goal.due;
  return [
    if (goal.target <= 0) const MissingGoalTarget(),
    if (goal.target > most || largest > most) AmountTooLarge(most),
    if (due != null && due.isBefore(goal.since)) const GoalDueBeforeStart(),
    if (least < 0) const GoalOverdrawn(),
  ];
}

/// Why a purchase read from outside the book cannot be kept to be booked:
/// an amount of nothing, or more than an amount of [currency] may be (any
/// currency's when none is given, as one read back is checked). One kept as
/// the message it came in ([Capture.text]) has no amount yet. A trade
/// ([Capture.trade]) has to be a whole one, as an entry's is.
List<RecordIssue> captureIssues(Capture capture, {String? currency}) => [
  if (capture.amount <= 0 && capture.text == null)
    const MissingAmount(trade: false),
  if (capture.amount > _mostIn(currency)) AmountTooLarge(_mostIn(currency)),
  if (capture.trade case final trade?) ...[
    if (trade.name.isEmpty && trade.code == null) const MissingHolding(),
    if (trade.shares <= 0) const MissingShares(),
    if (trade.shares > maxShares) const SharesTooLarge(maxShares),
    if (trade.amount <= 0 || !_isPrice(trade.price))
      const MissingAmount(trade: true),
    if (trade.amount > _mostIn(currency)) AmountTooLarge(_mostIn(currency)),
    if (trade.fee < 0 || trade.tax < 0) const NegativeCharge(),
  ],
];
