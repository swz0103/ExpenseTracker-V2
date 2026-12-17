// The loan count's corpus (D151): every loan probe of reviews 82, 84, 89
// and 92, each with the figures the bank would show (periods paid,
// periods overdue, the next period and 每月約), as one table. A probe
// that came out wrong once stays here, so no later rule can bring it
// back.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:ledger_loans/src/calc/loan_plan.dart';
import 'package:ledger_loans/src/calc/loan_progress.dart';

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
  DateTime? since,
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
  since: since,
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

// 1,000,000 at 2% over 240 months, 本息平均, from the first payment
// (R103-2 W).
final _big2 = loanSchedule(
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
    name: 'R103-4 L4: interest only, the person\'s count, paid on time',
    loan: () => loan(
      [pay(d(3), 1000), pay(d(4), 1000)],
      today: d(4, 1),
      rate: 1000,
      repay: LoanRepay.interest,
      anchor: (periods: 3, asOf: d(2, 1)),
      owed: 120000,
    ),
    truth: (paid: 5, overdue: 0, first: null, left: null),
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
  // Review 99.
  (
    name: 'R99-1 A2: 預繳 paid as two transfers, 3/15 and 3/17',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(2, 10), 10000),
      pay(d(2, 12), 10000),
    ], today: d(2, 13)),
    truth: (paid: 3, overdue: 0, first: 10000, left: 9),
  ),
  (
    name: 'R99-1 A2: then by 5/6 both settled on their days',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(2, 10), 10000),
      pay(d(2, 12), 10000),
    ], today: d(4, 1)),
    truth: (paid: 5, overdue: 0, first: 10000, left: 7),
  ),
  (
    name: 'R99-1 A3: the same 20,000 in one transfer',
    loan: () => loan([...onTime(0, 3), pay(d(2, 10), 20000)], today: d(2, 13)),
    truth: (paid: 3, overdue: 0, first: 10000, left: 9),
  ),
  (
    name: 'R99-1 K2: two transfers ahead under the person\'s count',
    loan: () => loan(
      [pay(d(2, 10), 10000), pay(d(2, 12), 10000)],
      today: d(2, 13),
      anchor: (periods: 3, asOf: d(2, 1)),
      owed: 70000,
    ),
    truth: (paid: 3, overdue: 0, first: 10000, left: 9),
  ),
  (
    name: 'R99-2 B: 30,000 paid off five days before period 10',
    loan: () => loan([...onTime(0, 9), pay(d(9, -5), 30000)], today: d(9, -4)),
    truth: (paid: 12, overdue: 0, first: null, left: null),
  ),
  (
    name: 'R99-2 B: and past the term, nothing overdue',
    loan: () => loan([...onTime(0, 9), pay(d(9, -5), 30000)], today: d(12, 1)),
    truth: (paid: 12, overdue: 0, first: null, left: null),
  ),
  (
    name: 'R99-2 B2: paid off twenty days before period 10',
    loan: () =>
        loan([...onTime(0, 9), pay(d(9, -20), 30000)], today: d(9, -19)),
    truth: (paid: 12, overdue: 0, first: null, left: null),
  ),
  (
    name: 'R99-2 B3: 預繳 1, then 20,000 that pays it off',
    loan: () => loan([
      ...onTime(0, 9),
      pay(d(9, -20), 10000),
      pay(d(9, -15), 20000),
    ], today: d(9, -14)),
    truth: (paid: 12, overdue: 0, first: null, left: null),
  ),
  (
    name: 'R99-2 B4: the last two periods, twenty days early',
    loan: () =>
        loan([...onTime(0, 10), pay(d(10, -20), 20000)], today: d(10, -19)),
    truth: (paid: 12, overdue: 0, first: null, left: null),
  ),
  (
    name: 'R99-3 D1: two kept payments ahead on a 縮短年限 loan',
    loan: () => loan(
      [...onTime(0, 2), pay(d(2), 40000, period: 3), pay(d(2, 11), 20000)],
      today: d(2, 12),
      prepay: (kind: LoanPrepay.shorten, on: d(2), keep: 10000),
    ),
    truth: (paid: 3, overdue: 0, first: 10000, left: 6),
  ),
  (
    name: 'R99-3 D2: and on 4/6, one taken, one still held',
    loan: () => loan(
      [...onTime(0, 2), pay(d(2), 40000, period: 3), pay(d(2, 11), 20000)],
      today: d(3, 1),
      prepay: (kind: LoanPrepay.shorten, on: d(2), keep: 10000),
    ),
    truth: (paid: 4, overdue: 0, first: 10000, left: 5),
  ),
  (
    name: 'R99-4 C: the terms changed after a 預繳: it pays period 4',
    loan: () => loan(
      [...onTime(0, 3), pay(d(2, 10), 10000)],
      today: d(3, 5),
      since: d(2, 20),
    ),
    truth: (paid: 4, overdue: 0, first: 10000, left: 8),
  ),
  (
    name: 'R99-6 E: 19,000 ahead holds one period; 9,000 is a prepayment',
    loan: () => loan([...onTime(0, 3), pay(d(2, 10), 19000)], today: d(2, 11)),
    truth: (paid: 3, overdue: 0, first: 9000, left: 9),
  ),
  (
    name: 'R99-7 F: overpaid by 10,000 three days before period 11',
    loan: () =>
        loan([...onTime(0, 10), pay(d(10, -3), 30000)], today: d(10, -2)),
    truth: (paid: 12, overdue: 0, first: null, left: null),
  ),
  (
    name: 'R99-9 Z: a kept payment below the interest settles no period',
    loan: () => loan(
      [pay(d(5), 100)],
      today: d(5, 1),
      rate: 1200,
      repay: LoanRepay.even,
      anchor: (periods: 3, asOf: d(2, 1)),
      owed: 90000,
      prepay: (kind: LoanPrepay.shorten, on: d(2, 1), keep: 100),
    ),
    truth: (paid: 3, overdue: 3, first: null, left: null),
  ),
  // Review 103.
  (
    name: 'R103-1 L1: 預繳 1, then 記一筆還款 第5期 10,000',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(2, 10), 10000),
      pay(d(2, 13), 10000, period: 5),
    ], today: d(2, 14)),
    truth: (paid: 5, overdue: 0, first: 10000, left: 7),
  ),
  (
    name: 'R103-1 L1: on 6/6, period 6 unpaid',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(2, 10), 10000),
      pay(d(2, 13), 10000, period: 5),
    ], today: d(5, 1)),
    truth: (paid: 5, overdue: 1, first: 10000, left: 7),
  ),
  (
    name: 'R103-1 L1: on 7/6, two unpaid',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(2, 10), 10000),
      pay(d(2, 13), 10000, period: 5),
    ], today: d(6, 1)),
    truth: (paid: 5, overdue: 2, first: 10000, left: 7),
  ),
  (
    name: 'R103-1 L2: 預繳 1, then 一般還款 20,000 said 第6期',
    loan: () => loan([
      ...onTime(0, 3),
      pay(d(2, 10), 10000),
      pay(d(2, 13), 20000, period: 6),
    ], today: d(2, 14)),
    truth: (paid: 6, overdue: 0, first: 10000, left: 6),
  ),
  (
    name: 'R103-1 L6: L1 under the person\'s count',
    loan: () => loan(
      [pay(d(2, 10), 10000), pay(d(2, 13), 10000, period: 5)],
      today: d(2, 14),
      anchor: (periods: 3, asOf: d(2, 1)),
      owed: 70000,
    ),
    truth: (paid: 5, overdue: 0, first: 10000, left: 7),
  ),
  (
    name: 'R103-1 L2: under the person\'s count',
    loan: () => loan(
      [pay(d(2, 10), 10000), pay(d(2, 13), 20000, period: 6)],
      today: d(2, 14),
      anchor: (periods: 3, asOf: d(2, 1)),
      owed: 60000,
    ),
    truth: (paid: 6, overdue: 0, first: 10000, left: 6),
  ),
  (
    name: 'R103-2 W: 1M at 2%, 190 plain whole transfers',
    loan: () => loan(
      [
        for (var i = 0; i < 190; i++)
          pay(d(i), _big2.first.payment, whole: true),
      ],
      today: d(189, 1),
      principal: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
    ),
    truth: (paid: 190, overdue: 0, first: null, left: 50),
  ),
  (
    name: 'R103-2 W: 200 of them, the book below nothing, the bank still owed',
    loan: () => loan(
      [
        for (var i = 0; i < 200; i++)
          pay(d(i), _big2.first.payment, whole: true),
      ],
      today: d(199, 1),
      principal: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
    ),
    truth: (paid: 200, overdue: 0, first: null, left: 40),
  ),
  (
    name: 'R103-3 L3: the payment NT\$1 under the estimate, 20 days early',
    loan: () => loan(
      [
        for (var i = 0; i < 3; i++) pay(d(i), _big2[i].payment, whole: true),
        pay(d(3, -20), _big2[3].payment - 1, whole: true),
      ],
      today: d(3, -19),
      principal: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
    ),
    truth: (paid: 3, overdue: 0, first: null, left: null),
  ),
  (
    name: 'R103-3 L3: settled on its day, nothing overdue',
    loan: () => loan(
      [
        for (var i = 0; i < 3; i++) pay(d(i), _big2[i].payment, whole: true),
        pay(d(3, -20), _big2[3].payment - 1, whole: true),
      ],
      today: d(3, 1),
      principal: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
    ),
    truth: (paid: 4, overdue: 0, first: null, left: null),
  ),
  (
    name: 'R103-3 L3b: NT\$5 under, principal apart',
    loan: () => loan(
      [
        for (var i = 0; i < 3; i++) pay(d(i), _big2[i].principal),
        pay(d(3, -20), _big2[3].principal - 5),
      ],
      today: d(3, -19),
      principal: 1000000,
      rate: 200,
      months: 240,
      repay: LoanRepay.even,
    ),
    truth: (paid: 3, overdue: 0, first: null, left: null),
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
/// The probes of a loan paid off: no 每月約 (review 99, 2).
const paidOffNames = {
  'R99-2 B: 30,000 paid off five days before period 10',
  'R99-2 B: and past the term, nothing overdue',
  'R99-2 B2: paid off twenty days before period 10',
  'R99-2 B3: 預繳 1, then 20,000 that pays it off',
  'R99-2 B4: the last two periods, twenty days early',
  'R99-7 F: overpaid by 10,000 three days before period 11',
};

const aheadOf = {
  'R103-3 L3: the payment NT\$1 under the estimate, 20 days early': 1,
  'R103-3 L3b: NT\$5 under, principal apart': 1,
  'R99-1 A2: 預繳 paid as two transfers, 3/15 and 3/17': 2,
  'R99-1 A3: the same 20,000 in one transfer': 2,
  'R99-1 K2: two transfers ahead under the person\'s count': 2,
  'R99-3 D1: two kept payments ahead on a 縮短年限 loan': 2,
  'R99-3 D2: and on 4/6, one taken, one still held': 1,
  'R99-6 E: 19,000 ahead holds one period; 9,000 is a prepayment': 1,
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
      final ahead = aheadOf[probe.name] ?? 0;
      expect(progress.paidAhead, ahead, reason: '預繳');
      // The next period is past those paid ahead (review 99, 5).
      expect(
        (progress.periodsPaid, progress.overdue, progress.nextPeriod),
        (t.paid, t.overdue, t.paid + ahead + 1),
        reason: 'paid, overdue, next',
      );
      if (paidOffNames.contains(probe.name)) {
        expect((progress.plan, progress.schedule), (null, null));
      }
      if (t.first case final first?) {
        expect(progress.plan?.first, first, reason: '每月約');
      }
      if (t.left case final left?) {
        expect(progress.schedule?.length, left, reason: 'months left');
      }
    });
  }

  test('review 99: random loans paid on time, ahead in separate transfers, '
      'with a 縮短年限 prepayment, a change of terms and an early payoff, '
      'count what the bank holds and takes', () {
    final rng = Random(99);
    var aheadSeen = 0;
    var payoffs = 0;
    var changes = 0;
    for (var trial = 0; trial < 300; trial++) {
      const share = 10000;
      final months = 12 + rng.nextInt(25);
      final pays = <Pay>[];
      // The period each repayment pays, by its payment day's index.
      final paidFor = <int>[];
      var owed = share * months;
      var term = months;
      LoanPrepayChoice? prepay;
      DateTime? since;
      var paidOff = false;
      var i = 0;
      while (i < term) {
        final pattern = rng.nextInt(8);
        if (pattern == 0 && i > 0 && i + 2 < term) {
          // Two periods ahead, two transfers, three weeks early.
          pays
            ..add(pay(d(i, -21), share))
            ..add(pay(d(i, -19), share));
          paidFor.addAll([i, i + 1]);
          owed -= 2 * share;
          i += 2;
          aheadSeen++;
        } else if (pattern == 1 && i > 0) {
          // One period ahead, three weeks early.
          pays.add(pay(d(i, -20), share));
          paidFor.add(i);
          owed -= share;
          i++;
        } else if (pattern == 2 && prepay == null && i + 6 < term) {
          // Its period and two more as principal, answered 縮短年限.
          pays.add(pay(d(i), 3 * share, period: i + 1));
          paidFor.add(i);
          prepay = (kind: LoanPrepay.shorten, on: d(i), keep: share);
          owed -= 3 * share;
          term -= 2;
          i++;
        } else if (pattern == 3 && i > 0 && rng.nextInt(4) == 0) {
          // Paid off twenty days before the next payment day.
          pays.add(pay(d(i, -20), owed));
          owed = 0;
          paidOff = true;
          payoffs++;
          break;
        } else {
          pays.add(pay(d(i), share));
          paidFor.add(i);
          owed -= share;
          i++;
        }
        if (since == null && i > 2 && rng.nextInt(6) == 0) {
          // The terms changed (the same terms typed again) a day later.
          since = pays.last.day.add(const Duration(days: 1));
          changes++;
        }
      }
      final today = paidOff
          ? pays.last.day.add(const Duration(days: 1))
          : d(i - 1, 1 + rng.nextInt(10));
      final progress = loan(
        pays,
        today: today,
        months: months,
        principal: share * months,
        prepay: prepay,
        since: since != null && since.isAfter(today) ? null : since,
      );
      final reason = 'trial $trial';
      if (paidOff) {
        expect(
          (progress.periodsPaid, progress.paidAhead, progress.plan),
          (prepay == null ? months : progress.periodsPaid, 0, null),
          reason: reason,
        );
        continue;
      }
      final settled = paidFor.where((k) => !d(k).isAfter(today)).length;
      final ahead = paidFor.length - settled;
      expect(
        (progress.periodsPaid, progress.paidAhead, progress.overdue),
        (settled, ahead, 0),
        reason: reason,
      );
      expect(progress.nextPeriod, settled + ahead + 1, reason: reason);
      if (progress.plan case final plan?) {
        expect(plan.first, share, reason: reason);
      }
    }
    expect(aheadSeen, greaterThan(50));
    expect(payoffs, greaterThan(20));
    expect(changes, greaterThan(20));
  });

  test('R103-5: while held, what was paid beside the periods ahead is '
      'known; once they are taken, it is not', () {
    final held = loan([...onTime(0, 3), pay(d(2, 10), 19000)], today: d(2, 11));
    expect((held.paidAhead, held.prepaidBeside), (1, 9000));
    final taken = loan([...onTime(0, 3), pay(d(2, 10), 19000)], today: d(3, 1));
    expect((taken.paidAhead, taken.prepaidBeside), (0, 0));
    final whole = loan([
      ...onTime(0, 3),
      pay(d(2, 10), 20000),
    ], today: d(2, 11));
    expect((whole.paidAhead, whole.prepaidBeside), (2, 0));
  });

  test('review 103: random loans repaid by plain transfers booked whole, '
      'with or without the person\'s count, some a dollar short, some '
      'ahead, some periods said after one held, read paid off only at the '
      'true end', () {
    final rng = Random(103);
    var shortSeen = 0;
    var saidAfter = 0;
    for (var trial = 0; trial < 120; trial++) {
      final rate = 50 + rng.nextInt(350);
      final months = 24 + rng.nextInt(60);
      final principal = 200000 + rng.nextInt(800000);
      final bank = loanSchedule(
        amount: principal,
        rate: rate,
        months: months,
        repay: LoanRepay.even,
      )!;
      final k = rng.nextBool() ? 0 : 1 + rng.nextInt(6);
      final pays = <Pay>[];
      final dueOf = <int>[];
      // The bank's balance after each period, a dollar short adding up.
      var short = 0;
      var i = k;
      var heldOne = false;
      while (i < months) {
        final period = bank[i];
        var amount = period.payment;
        if (i < months - 1 && rng.nextInt(6) == 0) {
          amount -= 1;
          short++;
          shortSeen++;
        }
        final early = i > k && i < months - 1 && rng.nextInt(5) == 0;
        if (heldOne && rng.nextInt(2) == 0) {
          // 記一筆還款 after one held: the next period not held, said.
          pays.add(pay(d(i), amount, whole: true, period: i + 1));
          saidAfter++;
        } else {
          pays.add(pay(early ? d(i, -20) : d(i), amount, whole: true));
        }
        heldOne = early;
        dueOf.add(i);
        i++;
      }
      // The last payment carries what the dollars short left.
      final last = pays.removeLast();
      pays.add(pay(last.day, last.amount + short, whole: true));
      LoanProgress at(int upTo, DateTime today) {
        final booked = pays.take(upTo).toList();
        return loan(
          booked,
          today: today,
          principal: principal,
          rate: rate,
          months: months,
          repay: LoanRepay.even,
          anchor: k == 0 ? null : (periods: k, asOf: d(k - 1, 1)),
          owed:
              (k == 0 ? principal : bank[k - 1].balance) -
              booked.fold(0, (sum, p) => sum + p.amount),
        );
      }

      for (var n = 1; n <= pays.length; n++) {
        final today = d(dueOf[n - 1], 1);
        final progress = at(n, today);
        final reason = 'trial $trial after $n';
        if (n < pays.length) {
          expect(progress.paidOff, isFalse, reason: reason);
          expect(
            progress.periodsPaid + progress.paidAhead,
            k + n,
            reason: reason,
          );
          expect(progress.overdue, 0, reason: reason);
        } else {
          expect(progress.paidOff, isTrue, reason: reason);
          expect(progress.periodsPaid, months, reason: reason);
        }
      }
    }
    expect(shortSeen, greaterThan(100));
    expect(saidAfter, greaterThan(20));
  });
}
