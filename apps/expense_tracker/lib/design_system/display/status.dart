/// How every status is shown: for each status value, its words, its
/// colour, its glyph, what a screen reader says, and a stable id for the
/// home widget. The only place status words are written; whether a state
/// holds is decided by the rules (`packages/domain` for cards and
/// holdings, `modules/budgets` for budgets, `src/core/ledger/rules/` for
/// recurring items),
/// never here and never on a screen. A module's statuses are shown by
/// the module (the loans module's advances), in the same [StatusLook].
library;

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart';
import 'package:domain/investments.dart' show HoldingStatus;

import 'package:design/glyphs.dart';
import 'package:design/status_look.dart';
import 'package:design/theme.dart';

import 'package:ledger_budgets/calc/budget_status.dart';

import '../../src/core/ledger/rules/recurring_rules.dart';

import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';

import 'status_messages.dart';

export 'package:design/status_look.dart';

export 'status_messages.dart';

/// A card's last statement on screen: 已繳清, 11/20 繳款 · 還有 3 天,
/// 今天繳款 or 已逾期 2 天, short enough for an account card's line; read
/// out with the due day and the days left or late. The days count to the
/// day it can be paid without being late (`payBy`), as the rule does. The
/// same words on the card's page, the account list and 總覽 (D22).
StatusLook cardBillLook(CardBillStatus status) => switch (status) {
  BillNotYetBilled() => const StatusLook(
    id: 'notBilled',
    words: StatusWords.notBilled,
    color: AppColors.muted,
    glyph: Glyph.card,
  ),
  final BillDue due => StatusLook(
    id: 'due',
    words: _dueWords(due),
    spoken:
        '${formatMd(_day(due.dueOn))} 繳款，${StatusWords.daysLeft} ${countOf(due.daysLeft, CountUnit.days)}',
    color: AppColors.muted,
    glyph: Glyph.calendar,
  ),
  BillDueToday() => const StatusLook(
    id: 'dueToday',
    words: StatusWords.dueTodayCard,
    color: Palette.gold,
    glyph: Glyph.bell,
    alerts: true,
  ),
  BillOverdue(:final dueOn, :final days) => StatusLook(
    id: 'overdue',
    words: '${StatusWords.overdue} ${countOf(days, CountUnit.days)}',
    spoken:
        '${formatMd(_day(dueOn))} 繳款，${StatusWords.overdue} ${countOf(days, CountUnit.days)}',
    color: AppColors.negative,
    glyph: Glyph.bell,
    alerts: true,
  ),
  BillPaid() => const StatusLook(
    id: 'paid',
    words: StatusWords.paid,
    color: AppColors.positive,
    glyph: Glyph.check,
  ),
};

DateTime _day(BusinessDate d) => d.asUtcMidnight;

/// A card bill's words with [postponed] (「順延至 11/23」, from
/// `postponedTo`) after the due day while it is due on a day off and not
/// yet late: 「11/21 繳款 · 順延至 11/23 · 還有 2 天」. The card's page and the account
/// list write it this way.
String cardBillWords(CardBillStatus status, {String? postponed}) =>
    status is BillDue && postponed != null
    ? _dueWords(status, postponed: postponed)
    : cardBillLook(status).words;

/// A bill due in some days: its due day, when it moved the day it can be
/// paid, and the days left: 「11/21 繳款 · 順延至 11/23 · 還有 2 天」.
String _dueWords(BillDue status, {String? postponed}) => [
  '${formatMd(_day(status.dueOn))} 繳款',
  ?postponed,
  '${StatusWords.daysLeft} ${countOf(status.daysLeft, CountUnit.days)}',
].join(' · ');

/// A budget on screen: within, 快用完 or 超支. Its badge is the one
/// treatment of an alert; the figure beside it is written after
/// [budgetLead].
StatusLook budgetLook(BudgetStatus status) => switch (status) {
  BudgetWithin() => const StatusLook(
    id: 'within',
    words: StatusWords.left,
    color: AppColors.muted,
    glyph: Glyph.gauge,
  ),
  BudgetNear() => const StatusLook(
    id: 'near',
    words: StatusWords.near,
    color: Palette.gold,
    glyph: Glyph.hourglass,
    alerts: true,
  ),
  BudgetOver() => const StatusLook(
    id: 'over',
    words: StatusWords.over,
    color: AppColors.negative,
    glyph: Glyph.gauge,
    alerts: true,
  ),
};

/// The word before a budget's figure: 剩 what is left, or 超支 by how
/// much it is over.
String budgetLead(BudgetStatus status) =>
    status is BudgetOver ? StatusWords.over : StatusWords.left;

/// The figure after [budgetLead]: what is left, or how much over.
int budgetFigure(BudgetStatus status) => switch (status) {
  BudgetWithin(:final left) || BudgetNear(:final left) => left,
  BudgetOver(:final by) => by,
};

/// A holding on screen: held, or 已賣光.
StatusLook holdingLook(HoldingStatus status) => switch (status) {
  HoldingStatus.held => const StatusLook(
    id: 'held',
    words: StatusWords.held,
    color: AppColors.ink,
    glyph: Glyph.pie,
  ),
  HoldingStatus.soldOut => const StatusLook(
    id: 'soldOut',
    words: StatusWords.soldOut,
    color: AppColors.muted,
    glyph: Glyph.check,
  ),
};

/// One period of a recurring item on screen.
StatusLook recurringLook(RecurringPeriodStatus status) => switch (status) {
  RecurringPeriodStatus.upcoming => const StatusLook(
    id: 'upcoming',
    words: StatusWords.upcoming,
    color: AppColors.muted,
    glyph: Glyph.calendar,
  ),
  RecurringPeriodStatus.due => const StatusLook(
    id: 'due',
    words: StatusWords.due,
    color: AppColors.accent,
    glyph: Glyph.bell,
  ),
  RecurringPeriodStatus.booked => const StatusLook(
    id: 'booked',
    words: StatusWords.booked,
    color: AppColors.positive,
    glyph: Glyph.check,
  ),
  RecurringPeriodStatus.skipped => const StatusLook(
    id: 'skipped',
    words: StatusWords.skipped,
    color: AppColors.faint,
    glyph: Glyph.next,
  ),
  RecurringPeriodStatus.paused => const StatusLook(
    id: 'paused',
    words: StatusWords.paused,
    color: AppColors.faint,
    glyph: Glyph.hourglass,
  ),
};

/// The words of a day of recurring items once each is booked or let go:
/// 已入帳, 已略過, or both when the day has some of each.
String settledDayWords(Iterable<RecurringPeriodStatus> statuses) {
  final booked = statuses.contains(RecurringPeriodStatus.booked);
  final skipped = statuses.contains(RecurringPeriodStatus.skipped);
  return [
    if (booked) StatusWords.booked,
    if (skipped) StatusWords.skipped,
  ].join(' · ');
}
