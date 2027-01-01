import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:design/display/date.dart';
import 'package:design/theme.dart';
import 'package:domain/credit_cards.dart'
    show BillDue, BillPaid, CardScheduleChange;
import 'package:expense_tracker/design_system/display/status.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/app/ledger_cards.dart';
import 'package:ledger_cards/testing.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The cards the policy is asked about: the defaults, plain days, days
/// changed from the next close on and a moved close.
final _cards = [
  const Account('plain', '預設', AccountKind.card, 0, dueDay: 15),
  const Account('days', '日常卡', AccountKind.card, 0, closingDay: 25, dueDay: 10),
  Account(
    'changed',
    '改過',
    AccountKind.card,
    0,
    closingDay: 20,
    dueDay: 5,
    history: [
      CardScheduleChange(
        until: BusinessDate(2026, 12, 20),
        closingDay: 10,
        dueDay: 28,
      ),
    ],
  ),
  Account(
    'moved',
    '挪過',
    AccountKind.card,
    0,
    closingDay: 31,
    dueDay: 15,
    closes: {DateTime.utc(2026, 11, 30): DateTime.utc(2026, 11, 27)},
  ),
];

Ledger _ledger(DateTime today, {BillingPolicy? billing}) => Ledger(
  today: today,
  accounts: _cards,
  categories: const [],
  entries: const [],
  holdings: const [],
  budgets: const [],
  recurring: const [],
  billing: billing ?? const ScheduleBilling(),
);

CardSummary _summary(Ledger ledger, String id) => CardSummary.of(
  ledger.account(id),
  book: LedgerCards(ledger),
  today: ledger.today,
);

/// Every day from [from] for [days] days.
Iterable<DateTime> _days(DateTime from, int days) =>
    Iterable.generate(days, (i) => from.add(Duration(days: i)));

/// A policy unlike any card's: every statement runs a calendar month,
/// on the 3rd and the 17th.
final class _Odd implements BillingPolicy {
  @override
  BillingDays billingDays(Account card, {DateTime? close}) =>
      (closing: 3, due: 17);

  @override
  (DateTime, DateTime, DateTime) statementOf(Account card, DateTime day) => (
    DateTime.utc(day.year, day.month),
    DateTime.utc(day.year, day.month, 28),
    DateTime.utc(day.year, day.month, 28).add(const Duration(days: 17)),
  );

  @override
  (DateTime, DateTime, DateTime) closedBy(Account card, DateTime day) =>
      statementOf(card, day.subtract(const Duration(days: 28)));

  @override
  int billedPeriods(Account card, Entry e, DateTime at) => 0;
}

void main() {
  group('the schedule policy bills as the card always has', () {
    const policy = ScheduleBilling();

    test('the statement a day falls into and the last one closed', () {
      for (final card in _cards) {
        for (final day in _days(DateTime.utc(2026, 1, 1), 500)) {
          final end = card.closingOn(day);
          final (start, due) = card.cycleEnding(end);
          expect(policy.closedBy(card, day), (start, end, due));
          // The statement after a close starts the day after it.
          final next = policy.statementOf(
            card,
            end.add(const Duration(days: 1)),
          );
          expect(next.$1, end.add(const Duration(days: 1)));
          // A day is in the statement closing on or after it.
          final (from, to, _) = policy.statementOf(card, day);
          expect(!day.isBefore(from) && !day.isAfter(to), isTrue);
        }
      }
    });

    test('the days of the statement under way are the days set now; of '
        'a given statement, the days it closed on', () {
      for (final card in _cards) {
        final schedule = card.schedule;
        expect(policy.billingDays(card), (
          closing: schedule.closingDay,
          due: schedule.dueDay,
        ));
      }
      final changed = _cards[2];
      expect(policy.billingDays(changed, close: DateTime.utc(2026, 11, 10)), (
        closing: 10,
        due: 28,
      ));
      expect(policy.billingDays(changed, close: DateTime.utc(2026, 12, 20)), (
        closing: 20,
        due: 5,
      ));
    });

    test('instalments are billed as the card bills them', () {
      final card = _cards[1];
      final e = Entry(
        id: 'tv',
        date: DateTime.utc(2026, 3, 30),
        type: EntryType.expense,
        amount: 10001,
        account: card.id,
        installments: 6,
      );
      for (final day in _days(DateTime.utc(2026, 3, 1), 300)) {
        expect(policy.billedPeriods(card, e, day), card.billedPeriods(e, day));
      }
    });
  });

  group('the statements, the card page and 帳戶 agree', () {
    test('on every day of a year and a half, for every card', () {
      for (final today in _days(DateTime.utc(2026, 1, 1), 540)) {
        final ledger = _ledger(today);
        for (final card in _cards) {
          final summary = _summary(ledger, card.id);
          final statement = ledger.statementService.statement(card);
          final closed = ledger.billing.closedBy(
            card,
            today.subtract(const Duration(days: 1)),
          );
          expect(statement, closed);
          expect((summary.start, summary.end, summary.due), statement);
          final days = ledger.billing.billingDays(card);
          expect(
            (summary.closingDay, summary.dueDay),
            (days.closing, days.due),
          );
          expect(
            summary.nextClose,
            ledger.billing
                .statementOf(card, summary.end.add(const Duration(days: 1)))
                .$2,
          );
        }
      }
    });

    testWidgets('帳戶 says the due day the card page says', (tester) async {
      for (final policy in [const ScheduleBilling(), _Odd()]) {
        final ledger = _ledger(DateTime.utc(2026, 12, 2), billing: policy);
        for (final card in _cards) {
          final summary = _summary(ledger, card.id);
          final status = ledger.statementService.billStatus(card);
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(),
              home: Scaffold(
                body: AccountCard(
                  ledger: ledger,
                  account: ledger.account(card.id),
                ),
              ),
            ),
          );
          expect(
            find.textContaining(switch (status) {
              BillDue() =>
                postponedTo(summary.due, payByOf(summary.due)) ??
                    formatMd(summary.due),
              // Paid: the day the next closes.
              BillPaid() => '${formatMd(summary.nextClose)} 結帳',
              _ => cardBillWords(status),
            }),
            findsOneWidget,
          );
        }
      }
    });

    test('another policy is read by all three, not the card\'s days', () {
      final today = DateTime.utc(2026, 12, 2);
      final ledger = _ledger(today, billing: _Odd());
      for (final card in _cards) {
        final summary = _summary(ledger, card.id);
        final expected = _Odd().closedBy(
          card,
          today.subtract(const Duration(days: 1)),
        );
        expect(ledger.statementService.statement(card), expected);
        expect((summary.start, summary.end, summary.due), expected);
        expect((summary.closingDay, summary.dueDay), (3, 17));
      }
    });
  });
}
