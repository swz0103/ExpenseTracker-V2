/// A loan's terms and what the book says of it (D142, D144, D145):
/// kept by the app by the loan account's id, read by the loans module.
/// Shared here so the app's ledger core and the module have one source
/// (review 86, R86-4).
library;

/// How a loan is paid back: the same each month (本息平均攤還), the same
/// share of the loan each month (本金平均攤還), or only the interest.
enum LoanRepay { even, principal, interest }

/// A payment into a loan: its day and the principal it paid back, the
/// amount transferred into the loan.
typedef LoanPayment = ({DateTime day, int amount});

/// What a prepayment does to what is left (D145): the same payment over
/// fewer months ([shorten], 縮短年限), or the same months at a lower
/// payment ([lower], 降低月付金).
enum LoanPrepay { shorten, lower }

/// The periods of a loan paid as the person counted them (D144, 目前已繳
/// 幾期): `periods` paid on `asOf`.
typedef LoanAnchor = ({int periods, DateTime asOf});

/// A repayment that says which period it pays (D144): its day, and the
/// period, counted from 1.
typedef LoanMark = ({DateTime day, int period});

/// A repayment that says no period (review 82, 1): its day, what it
/// paid back, and whether it was booked whole, its interest inside
/// (review 84, 6: a plain 轉帳, an import, a CSV row).
typedef LoanUnmarked = ({DateTime day, int amount, bool whole});

/// What the last prepayment chose (D145): from `on`, `kind`; for
/// [LoanPrepay.shorten] the payment ([LoanRepay.even]) or the principal
/// a month ([LoanRepay.principal]) the bank keeps, `keep`, always more
/// than nothing. The months are never cut with it (review 82, 3): the
/// term ends when the balance at `keep` a month does, so deleting,
/// reducing or undoing the prepayment's entry changes the end with it.
typedef LoanPrepayChoice = ({LoanPrepay kind, DateTime on, int? keep});

/// What a loan costs and how it is paid: its yearly interest in
/// hundredths of a percent (215 is 2.15%), how many months it runs, how
/// it is paid back, the account it is paid from and the day of its first
/// payment ([start], D131: the months gone are counted from it), the day
/// its rate, months or way of paying back last changed ([changedOn],
/// review 76, 2: the payments before it count by the calendar, those
/// after by amounts at the terms now), the periods the person said were
/// paid ([anchor], D144) and what the last prepayment chose ([prepay],
/// D145); each null when not given.
///
/// Kept by the app, by the loan account's id (D142), and read by the
/// loans module: the account itself knows nothing of them.
final class LoanTerms {
  const LoanTerms({
    this.rate,
    this.months,
    this.repay,
    this.payFrom,
    this.start,
    this.changedOn,
    this.anchor,
    this.prepay,
  });

  final int? rate;
  final int? months;
  final LoanRepay? repay;
  final String? payFrom;
  final DateTime? start;
  final DateTime? changedOn;
  final LoanAnchor? anchor;
  final LoanPrepayChoice? prepay;

  /// What [prepay] was kept for (review 78, 6): the rate, months and way
  /// of paying back, as one word. Read back beside terms an older app
  /// changed without knowing of it, it differs, and the choice is then
  /// unknown. [changedOn] is not sealed (review 82, 5): an app that
  /// knows it but not the seal writes it right.
  String get seal => '${rate ?? ''}/${months ?? ''}/${repay?.name ?? ''}';

  /// These terms, with [prepay] dropped as unknown when [kept], the
  /// [seal] they were written with, is not theirs.
  LoanTerms sealedAs(String? kept) => kept == null || kept == seal
      ? this
      : LoanTerms(
          rate: rate,
          months: months,
          repay: repay,
          payFrom: payFrom,
          start: start,
          changedOn: changedOn,
          anchor: anchor,
        );

  /// Whether nothing is given, so the account keeps no terms.
  bool get isEmpty =>
      rate == null &&
      months == null &&
      repay == null &&
      payFrom == null &&
      start == null &&
      changedOn == null &&
      anchor == null &&
      prepay == null;
}

/// What the book and a loan's terms say of the loan today (D144): the
/// facts `LoanProgress` (the loans module) counts its periods from. The
/// app's ledger reads them (`BalanceService.loanStanding`), so its core
/// needs no type of the module (review 86, R86-4).
base class LoanStanding {
  const LoanStanding({
    required this.owed,
    required this.rate,
    required this.months,
    required this.repay,
    required this.start,
    required this.today,
    this.anchor,
    this.marks = const [],
    this.unmarked = const [],
    this.paid = const [],
    this.whole = const [],
    this.since,
    this.borrowed,
    this.prepay,
    this.dueDay,
  });

  /// What the book says is still owed today.
  final int? owed;

  /// The yearly rate in hundredths of a percent; null is no interest.
  final int? rate;

  /// The months the loan runs, as its terms keep them now.
  final int? months;
  final LoanRepay repay;

  /// The day of the first payment, from which payment days are counted.
  final DateTime? start;
  final DateTime today;

  /// The count the person gave, if any (D144).
  final LoanAnchor? anchor;

  /// The repayments that say which period they pay (D144).
  final List<LoanMark> marks;

  /// The repayments that say no period (review 82, 1): a plain 轉帳 into
  /// the loan, an import, a CSV row or one booked by an older app.
  final List<LoanUnmarked> unmarked;

  /// The payments booked, for the fallback count (`paymentsMade`) and
  /// for what the payments booked whole hid (`owedTruly`).
  final List<LoanPayment> paid;
  final List<LoanPayment> whole;
  final DateTime? since;
  final int? borrowed;

  /// What the last prepayment chose (D145); null when none did.
  final LoanPrepayChoice? prepay;

  /// The day of the month it is paid on, as the account keeps it.
  final int? dueDay;
}
