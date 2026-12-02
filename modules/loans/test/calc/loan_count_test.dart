// The loan count's corpus (D151): every loan probe of reviews 82, 84, 89
// and 92, each with the figures the bank would show (periods paid,
// periods overdue, the next period and 每月約), as one table. A probe
// that came out wrong once stays here, so no later rule can bring it
// back.
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:ledger_loans/calc/loan_plan.dart';
import 'package:ledger_loans/calc/loan_progress.dart';

/// A repayment as a probe books it: its day, what it paid in, whether
/// booked whole (its interest inside), and the period it says, if any.
typedef Pay = ({DateTime day, int amount, bool whole, int? period});

Pay pay(DateTime day, int amount, {int? period, bool whole = false}) =>
    (day: day, amount: amount, whole: whole, period: period);

/// The [n]th payment day of the small loan, first paid on 2020/1/5.
DateTime d(int n, [int days = 0]) =>
    DateTime.utc(2020, 1 + n, 5).add(Duration(days: days));

/// A loan of [principal] at [rate] over [months], first paid on [start],
/// with [pays] booked; [owed] as the book has it, by default what was
/// borrowed less what was paid in.
LoanProgress loan(
  List<Pay> pays, {
  required DateTime today,
  int principal = 120000,
  int rate = 0,
  int months = 12,
  LoanRepay repay = LoanRepay.principal,
  DateTime? start,
  bool noStart = false,
  LoanAnchor? anchor,
  int? owed,
  LoanPrepayChoice? prepay,
}) => LoanProgress(
  owed: owed ?? principal - pays.fold(0, (sum, p) => sum + p.amount),
  rate: rate,
  months: months,
  repay: repay,
  start: noStart ? null : start ?? d(0),
  today: today,
  anchor: anchor,
  marks: [
    for (final p in pays)
      if (p.period case final period?) (day: p.day, period: period),
  ],
  unmarked: [
    for (final p in pays)
      if (p.period == null) (day: p.day, amount: p.amount, whole: p.whole),
  ],
  paid: [
    for (final p in pays)
      if (!p.whole) (day: p.day, amount: p.amount),
  ],
  whole: [
    for (final p in pays)
      if (p.whole) (day: p.day, amount: p.amount),
  ],
  borrowed: principal,
  prepay: prepay,
);

/// What a probe should read: the periods paid and overdue, and 每月約's
/// first payment and months, when given.
typedef Truth = ({int paid, int overdue, int? first, int? left});

/// One probe: its name, the review it came from and the loan it reads.
typedef Probe = ({String name, LoanProgress Function() loan, Truth truth});

List<Pay> onTime(int from, int to, [int amount = 10000]) => [
  for (var i = from; i < to; i++) pay(d(i), amount),
];

// 1,000,000 at 2% over 240 months, 本息平均 (R92-5 E2).
final _big = loanSchedule(
  amount: 1000000,
  rate: 200,
  months: 240,
  repay: LoanRepay.even,
)!;

final List<Probe> corpus = [
  // Review 92, 1: a catch-up that falls short carries, not prepays.
  (
    name: 'R92-1 P1: 16,000 with 3 due',
    loan: () => loan([...onTime(0, 2), pay(d(4), 16000)], today: d(4, 1)),
    truth: (paid: 3, overdue: 2, first: null, left: null),
  ),
  (
    name: 'R92-1 P2: then 10,000 at due5 and due6',
    loan: () => loan([
      ...onTime(0, 2),
      pay(d(4), 16000),
      pay(d(5), 10000),
      pay(d(6), 10000),
    ], today: d(6, 1)),
    truth: (paid: 5, overdue: 2, first: null, left: null),
  ),
  (
    name: 'R92-1 P3: then 24,000 at due7, 8 periods paid in all',
    loan: () => loan([
      ...onTime(0, 2),
      pay(d(4), 16000),
      pay(d(5), 10000),
      pay(d(6), 10000),
      pay(d(7), 24000),
    ], today: d(7, 1)),
    truth: (paid: 8, overdue: 0, first: 10000, left: 4),
  ),
  // Review 92, 2: a period said is the count's, not a floor.
  (
    name: 'R92-2 D1: 一般還款 of 30,000 said 第6期',
    loan: () =>
        loan([...onTime(0, 3), pay(d(3), 30000, period: 6)], today: d(3, 1)),
    truth: (paid: 6, overdue: 0, first: 10000, left: 6),
  ),
  (
    name: 'R92-2 D2: then unmarked 10,000 at due6 and due7',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(3), 30000, period: 6),
      pay(d(6), 10000),
      pay(d(7), 10000),
    ], today: d(7, 1)),
    truth: (paid: 8, overdue: 0, first: 10000, left: 4),
  ),
  (
    name: 'R92-2 D3: then due8',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(3), 30000, period: 6),
      pay(d(6), 10000),
      pay(d(7), 10000),
      pay(d(8), 10000),
    ], today: d(8, 1)),
    truth: (paid: 9, overdue: 0, first: 10000, left: 3),
  ),
  // Review 92, 3: a lump on top of the month's payment is no period.
  (
    name: 'R92-3 B1: 30,000 three days after due2',
    loan: () => loan([...onTime(0, 3), pay(d(2, 3), 30000)], today: d(2, 4)),
    truth: (paid: 3, overdue: 0, first: 6666, left: 9),
  ),
  (
    name: 'R92-3 B4: then 記一筆還款 at the bank\'s 6,666, 第4期 and 第5期',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(2, 3), 30000),
      pay(d(3), 6666, period: 4),
      pay(d(4), 6666, period: 5),
    ], today: d(4, 1)),
    truth: (paid: 5, overdue: 0, first: 6666, left: 7),
  ),
  // Review 92, 4: a payment a few days early is that due day's.
  (
    name: 'R92-4 A3: due3 missed, 20,000 three days before due4',
    loan: () => loan([...onTime(0, 3), pay(d(4, -3), 20000)], today: d(4, -2)),
    truth: (paid: 5, overdue: 0, first: 10000, left: 7),
  ),
  (
    name: 'R92-4 A3b: then 10,000 three days early twice',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(4, -3), 20000),
      pay(d(5, -3), 10000),
      pay(d(6, -3), 10000),
    ], today: d(6, -2)),
    truth: (paid: 7, overdue: 0, first: 10000, left: 5),
  ),
  // Review 92, 5: with an anchor, a lump is no dozens of periods.
  (
    name: 'R92-5 E1: anchor 3, due3, then 40,000 at due4',
    loan: () => loan(
      [pay(d(3), 10000), pay(d(4), 40000)],
      today: d(4, 1),
      anchor: (periods: 3, asOf: d(2, 1)),
      owed: 120000 - 30000 - 50000,
    ),
    truth: (paid: 5, overdue: 0, first: 5714, left: 7),
  ),
  (
    name: 'R92-5 E2: 1M at 2%, anchor 12, then a 200,000 import',
    loan: () => loan(
      [pay(d(12), _big[12].principal), pay(d(13), 200000)],
      today: d(13, 1),
      principal: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
      anchor: (periods: 12, asOf: d(11, 1)),
      owed: _big[12].balance - 200000,
    ),
    truth: (
      paid: 14,
      overdue: 0,
      first: loanSchedule(
        amount: _big[12].balance - 200000,
        rate: 200,
        months: 240 - 14,
        repay: LoanRepay.even,
      )!.first.payment,
      left: 226,
    ),
  ),
  // Review 89, 1: an old catch-up keeps both its periods after a choice.
  (
    name: 'R89-1 J: catch-up of due3 at due4, then on time',
    loan: () => loan(
      [...onTime(0, 3), pay(d(4), 20000), ...onTime(5, 9)],
      today: d(8, 1),
      principal: 240000,
      months: 24,
    ),
    truth: (paid: 9, overdue: 0, first: 10000, left: 15),
  ),
  (
    name: 'R89-1 J: the same once 降低月付金 is answered',
    loan: () => loan(
      [...onTime(0, 3), pay(d(4), 20000), ...onTime(5, 9)],
      today: d(8, 1),
      principal: 240000,
      months: 24,
      prepay: (kind: LoanPrepay.lower, on: d(9), keep: null),
    ),
    truth: (paid: 9, overdue: 0, first: 10000, left: 15),
  ),
  (
    name: 'R89-1 J: the prepayment of 40,000 said 第10期',
    loan: () => loan(
      [
        ...onTime(0, 3),
        pay(d(4), 20000),
        ...onTime(5, 9),
        pay(d(9), 40000, period: 10),
      ],
      today: d(9, 1),
      principal: 240000,
      months: 24,
      prepay: (kind: LoanPrepay.lower, on: d(9), keep: null),
    ),
    truth: (paid: 10, overdue: 0, first: 7857, left: 14),
  ),
  (
    name: 'R89-1 J: and the next month unmarked, lowered',
    loan: () => loan(
      [
        ...onTime(0, 3),
        pay(d(4), 20000),
        ...onTime(5, 9),
        pay(d(9), 40000, period: 10),
        pay(d(10), 7857),
      ],
      today: d(10, 1),
      principal: 240000,
      months: 24,
      prepay: (kind: LoanPrepay.lower, on: d(9), keep: null),
    ),
    truth: (paid: 11, overdue: 0, first: 7857, left: 13),
  ),
  // Review 89, 4 and review 84, 3: a lump with no answer, no anchor.
  (
    name: 'R89-4 B: 50,000 at due5 with no answer',
    loan: () => loan([...onTime(0, 5), pay(d(5), 50000)], today: d(5, 1)),
    truth: (paid: 6, overdue: 0, first: 3333, left: 6),
  ),
  (
    name: 'R89-4 B: then the lowered 3,333',
    loan: () => loan([
      ...onTime(0, 5),
      pay(d(5), 50000),
      pay(d(6), 3333),
    ], today: d(6, 1)),
    truth: (paid: 7, overdue: 0, first: 3333, left: 5),
  ),
  // Review 84.
  (
    name: 'R84-4 C: 3 overdue',
    loan: () => loan(onTime(0, 3), today: d(5, 1)),
    truth: (paid: 3, overdue: 3, first: 10000, left: 9),
  ),
  (
    name: 'R84-4 C: then 一般還款 of 20,000 said 第5期',
    loan: () =>
        loan([...onTime(0, 3), pay(d(5, 1), 20000, period: 5)], today: d(5, 2)),
    truth: (paid: 5, overdue: 1, first: 10000, left: 7),
  ),
  (
    name: 'R84-5 D: a 2,000 extra after due2',
    loan: () => loan([...onTime(0, 3), pay(d(2, 5), 2000)], today: d(2, 6)),
    truth: (paid: 3, overdue: 0, first: 9777, left: 9),
  ),
  (
    name: 'R84-6 E: due3 split 6,000 and 4,000, unmarked',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(3), 6000),
      pay(d(3, 2), 4000),
    ], today: d(3, 3)),
    truth: (paid: 4, overdue: 0, first: 10000, left: 8),
  ),
  (
    name: 'R84-6 E: due3 paid whole in two halves',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(3), 5000, whole: true),
      pay(d(3, 2), 5000, whole: true),
    ], today: d(3, 3)),
    truth: (paid: 4, overdue: 0, first: 10000, left: 8),
  ),
  (
    name: 'R84-6: two periods at once, unmarked: one, and one paid ahead',
    loan: () => loan([...onTime(0, 2), pay(d(2), 20000)], today: d(2, 1)),
    truth: (paid: 3, overdue: 0, first: 10000, left: 9),
  ),
  (
    name: 'D151: the period paid ahead is settled on its payment day',
    loan: () => loan([...onTime(0, 2), pay(d(2), 20000)], today: d(3)),
    truth: (paid: 4, overdue: 0, first: 10000, left: 8),
  ),
  (
    name: 'D151: two periods ahead are held; three are a prepayment',
    loan: () => loan([...onTime(0, 3), pay(d(2, 3), 20000)], today: d(2, 4)),
    truth: (paid: 3, overdue: 0, first: 10000, left: 9),
  ),
  (
    name: 'R84-7 F: unmarked on the anchor\'s day',
    loan: () => loan(
      [pay(d(3), 10000)],
      today: d(3, 1),
      anchor: (periods: 3, asOf: d(3)),
      owed: 80000,
    ),
    truth: (paid: 4, overdue: 0, first: 10000, left: 8),
  ),
  (
    name: 'R84-7 F: marked on the anchor\'s day',
    loan: () => loan(
      [pay(d(3), 10000, period: 4)],
      today: d(3, 1),
      anchor: (periods: 3, asOf: d(3)),
      owed: 80000,
    ),
    truth: (paid: 4, overdue: 0, first: 10000, left: 8),
  ),
  (
    name: 'R84-8 J: interest only, unmarked principal is no period',
    loan: () => loan(
      [pay(d(3), 100000)],
      today: d(2, 10),
      repay: LoanRepay.interest,
      anchor: (periods: 3, asOf: d(2, 1)),
      owed: 20000,
    ),
    truth: (paid: 3, overdue: 0, first: null, left: null),
  ),
  (
    name:
        'D151: with a count and no first payment day, the payment days '
        'run on a month from its day',
    loan: () => loan(
      [pay(d(3), 10000)],
      today: d(3, 1),
      noStart: true,
      anchor: (periods: 3, asOf: d(2)),
      owed: 80000,
    ),
    truth: (paid: 4, overdue: 0, first: 10000, left: 8),
  ),
  // Review 82.
  (
    name:
        'R82-1 P1: 第8期, then a plain 10,000 the same day: 第9期 paid '
        'ahead, held until its day',
    loan: () => loan(
      [pay(d(7), 10000, period: 8), pay(d(7), 10000)],
      today: d(7, 1),
      anchor: (periods: 7, asOf: d(6, 1)),
      owed: 30000,
    ),
    truth: (paid: 8, overdue: 0, first: 10000, left: 4),
  ),
  (
    name: 'R82-1 P1: once 第9期\'s day comes, 9 paid, 10,000 a month',
    loan: () => loan(
      [pay(d(7), 10000, period: 8), pay(d(7), 10000)],
      today: d(8),
      anchor: (periods: 7, asOf: d(6, 1)),
      owed: 30000,
    ),
    truth: (paid: 9, overdue: 0, first: 10000, left: 3),
  ),
  (
    name:
        'R82-1 P1: the same plain 10,000 said 第9期, as the composer '
        'proposes it',
    loan: () => loan(
      [pay(d(7), 10000, period: 8), pay(d(7), 10000, period: 9)],
      today: d(7, 1),
      anchor: (periods: 7, asOf: d(6, 1)),
      owed: 30000,
    ),
    truth: (paid: 9, overdue: 0, first: 10000, left: 3),
  ),
  (
    name: 'R82-2 P2: 30,000 said 第5期 under anchor 7, 縮短年限',
    loan: () => loan(
      [pay(d(7), 30000, period: 5)],
      today: d(7, 1),
      anchor: (periods: 7, asOf: d(6, 1)),
      owed: 20000,
      prepay: (kind: LoanPrepay.shorten, on: d(7), keep: 10000),
    ),
    truth: (paid: 7, overdue: 1, first: 10000, left: 2),
  ),
];

/// The periods paid ahead and held (預繳) a probe reads; none for the
/// rest.
const aheadOf = {
  'R84-6: two periods at once, unmarked: one, and one paid ahead': 1,
  'D151: two periods ahead are held; three are a prepayment': 2,
  'R82-1 P1: 第8期, then a plain 10,000 the same day: 第9期 paid ahead, '
          'held until its day':
      1,
};

void main() {
  for (final probe in corpus) {
    test(probe.name, () {
      final progress = probe.loan();
      final t = probe.truth;
      expect(progress.paidAhead, aheadOf[probe.name] ?? 0, reason: '預繳');
      expect(
        (progress.periodsPaid, progress.overdue, progress.nextPeriod),
        (t.paid, t.overdue, t.paid + 1),
        reason: 'paid, overdue, next',
      );
      if (t.first case final first?) {
        expect(progress.plan?.first, first, reason: '每月約');
      }
      if (t.left case final left?) {
        expect(progress.schedule?.length, left, reason: 'months left');
      }
    });
  }
}
