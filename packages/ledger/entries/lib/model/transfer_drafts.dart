import 'entry.dart';

/// The transfers the screens open the composer on, and the ones the app
/// writes by itself, built one way: a [EntryType.transfer] under
/// [transferCategory] from one account to another. The words of a note
/// are the caller's.
final class TransferDrafts {
  const TransferDrafts({required this.main, required this.today});

  /// The main account: where money paid back lands and payments leave.
  final String main;

  /// The day a draft is dated.
  final DateTime today;

  /// A transfer of [amount] from [from] to [to] on [date].
  static Entry between({
    String id = '',
    required DateTime date,
    required String from,
    required String to,
    int amount = 0,
    String note = '',
    int fee = 0,
    int? received,
    String? feeAs,
    int? loanPeriod,
  }) => Entry(
    id: id,
    date: date,
    type: EntryType.transfer,
    amount: amount,
    account: from,
    category: transferCategory,
    note: note,
    to: to,
    fee: fee,
    received: received,
    feeAs: feeAs,
    loanPeriod: loanPeriod,
  );

  /// Money moved out of [account] into the main account, to fill in.
  Entry move(String account) => between(date: today, from: account, to: main);

  /// Money paid for [person] from the main account, to fill in.
  Entry lend(String person) => between(date: today, from: main, to: person);

  /// Money [person] pays back into the main account: all they [owed] by
  /// default, nothing when it is the other way round.
  Entry payBack(String person, {required int owed}) =>
      between(date: today, from: person, to: main, amount: owed < 0 ? 0 : owed);

  /// What [person] owed from the start and has not paid back, [amount]
  /// of it, as a row of what they owe (review 58, 1): no account it came
  /// from, dated [date], the day the book's first record of them was
  /// written, or today without one. That date only puts it in order, the
  /// oldest sum: no day is known for it, and [lentOn] gives none (R136-2).
  static Entry openingOwed(
    String person, {
    required DateTime date,
    required int amount,
  }) => Entry(
    id: openingOwedId(person),
    date: date,
    type: EntryType.transfer,
    amount: amount,
    account: '',
    category: transferCategory,
    to: person,
  );

  /// Whether [entry] is an [openingOwed] row, not a record of the book.
  static bool isOpeningOwed(Entry entry) =>
      entry.account.isEmpty && entry.id.startsWith(_openingPrefix);

  static const _openingPrefix = 'opening:';

  /// The day the sum [owed] was lent: its date, or null for what was owed
  /// from the start ([openingOwed]), whose day is not known. A person's
  /// account opened months ago once said 今天借出 (R136-2).
  static DateTime? lentOn(Entry owed) => isOpeningOwed(owed) ? null : owed.date;

  /// The id of [person]'s [openingOwed] row: made up, never kept.
  static String openingOwedId(String person) => '$_openingPrefix$person';

  /// What a payback keeps in [Entry.settles] when it is ticked against
  /// what the person owed from the start (review 62, 5): one word for
  /// every person, rather than the made-up id of their row.
  static const openingSettled = 'opening';

  /// What a payback keeps in [Entry.settles] for the sum [owed] ticked.
  static String settledAs(Entry owed) =>
      isOpeningOwed(owed) ? openingSettled : owed.id;

  /// Whether [id], kept in a payback's [Entry.settles], names what was
  /// owed from the start: [openingSettled], or the row's id as books
  /// before review 62 kept it.
  static bool namesOpening(String id) =>
      id == openingSettled || id.startsWith(_openingPrefix);

  /// A payment from the main account into [account], such as a loan or a
  /// card's statement.
  Entry payInto(String account, {int amount = 0, String note = ''}) =>
      between(date: today, from: main, to: account, amount: amount, note: note);

  /// A loan repayment into [loan] (D131): [principal] off what is owed,
  /// and [interest] as the transfer's fee, spending under
  /// [interestCategory], paying the loan's [period] (D144).
  Entry repay(
    String loan, {
    required int principal,
    required int interest,
    int? period,
  }) => between(
    date: today,
    from: main,
    to: loan,
    amount: principal,
    fee: interest,
    feeAs: interestCategory,
    loanPeriod: period,
  );
}
