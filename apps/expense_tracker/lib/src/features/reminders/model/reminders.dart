import 'package:ledger_budgets/ledger_budgets.dart';
import 'package:flutter/foundation.dart' show Listenable, VoidCallback;

import 'package:design/display/amount.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/display/date.dart';
import 'package:design/words/words.dart';

import 'reminder_rules.dart';

/// A day the ledger wants remembered, as a calendar shows it: recurring
/// items falling due and card payments.
final class Reminder {
  const Reminder({
    required this.key,
    required this.day,
    required this.title,
    this.note = '',
    this.daysAhead = 0,
    this.recurring,
    this._bare,
  });

  /// Stable across syncs, so the same reminder is not written twice.
  final String key;

  /// The day it falls on.
  final DateTime day;
  final String title;
  final String note;

  /// How many days before [day] to remind as well.
  final int daysAhead;

  /// The recurring item falling due, which a notification can confirm;
  /// null for a card payment.
  final String? recurring;

  /// [title] without the amount.
  final String? _bare;

  /// The two halves of [title] around its first colon, for a chip half a
  /// page wide: 繳卡費, and 玉山卡 12,345.
  (String what, String about) get halves => switch (title.indexOf('：')) {
    < 0 => ('', title),
    final at => (title.substring(0, at), title.substring(at + 1)),
  };

  /// This reminder without its amount, for a calendar that should not
  /// show one: 「繳卡費：玉山卡」.
  Reminder get withoutAmount => Reminder(
    key: key,
    day: day,
    title: _bare ?? title,
    note: note,
    daysAhead: daysAhead,
    recurring: recurring,
  );
}

/// The topics of the ledger what falls due rests on: entries (a booking,
/// a card's spending and payments, what was recorded today), accounts,
/// categories (budgets are named by them), budgets and recurring items.
/// Not the market: a new closing price changes no reminder.
const reminderTopics = {
  Topic.entries,
  Topic.accounts,
  Topic.categories,
  Topic.budgets,
  Topic.recurring,
};

/// The parts of the ledger what falls due is read from, its clock, and
/// its changes to follow: what the calendar and the notifications sync
/// from (docs/adr/0013-models-take-what-they-use.md).
final class ReminderBook implements Listenable {
  ReminderBook({
    required this._changes,
    required this._clock,
    required this._revision,
    required this.recurring,
    required this.recurringService,
    required this.accounts,
    required this.statementService,
    required this.entries,
    required this.budgetService,
    required this.categories,
    required this.usual,
    this._amountsHidden,
  });

  /// Changes of [reminderTopics] only.
  final Listenable _changes;
  final DateTime Function() _clock;

  /// The ledger's revision (`Ledger.revision`), which moves on with every
  /// change of the records what falls due is read from.
  final int Function() _revision;

  final RecurringReader recurring;
  final RecurringService recurringService;
  final AccountReader accounts;
  final StatementService statementService;
  final EntryReader entries;
  final BudgetService budgetService;

  /// The categories, for the id a budget is known by (`budgetIdOf`).
  final CategoryReader categories;

  /// What is recorded again and again lately, the most often first, each
  /// as its latest entry; what the evening nudge offers.
  final List<Entry> Function() usual;

  final bool Function()? _amountsHidden;

  /// Whether the 隱藏金額 switch is on: what goes to the phone's
  /// notifications then names no amount (review 51 4).
  bool get amountsHidden => _amountsHidden?.call() ?? false;

  /// The ledger's today, read each time: a book followed past midnight
  /// moves on with it.
  DateTime get today => _clock();

  @override
  void addListener(VoidCallback listener) => _changes.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _changes.removeListener(listener);

  Account account(String id) => accounts.resolve(id);

  /// The first day of the one window what falls due is read in, for the
  /// notifications and the calendar alike (D68): as far back as a day
  /// still unbooked is told ([ReminderKind.due]'s grace), so an overdue
  /// day is in both, or in neither.
  DateTime get windowStart => today.subtract(ReminderKind.due.grace);

  /// The ledger's revision and day what is kept in [_kept] was worked
  /// out for.
  (int, DateTime)? _keptFor;

  /// The answers of [keptPerChange], by key.
  final _kept = <Object, Object>{};

  /// What [make] works out, once per change of the ledger and per day,
  /// under [key] (which holds whatever else the answer depends on): the
  /// notifications' plan, their budget notices and the calendar all
  /// follow the book and ask after each change (review 113, R113-4), and
  /// share the one answer, which [make] gives unmodifiable as it is
  /// shared. [key] holds nothing [make] reads through the clock or the
  /// ledger: those move the revision or the day on.
  T keptPerChange<T extends Object>(Object key, T Function() make) {
    final now = (_revision(), today);
    if (now != _keptFor) {
      _kept.clear();
      _keptFor = now;
    }
    if (_kept[key] case final T kept) return kept;
    final made = make();
    _kept[key] = made;
    return made;
  }

  /// What falls due in the window from [windowStart] to the horizon: what
  /// the notifications are about and what the calendar holds. Worked out
  /// once per change and day ([keptPerChange]).
  List<Reminder> dueReminders() => keptPerChange(
    #dueReminders,
    () => List<Reminder>.unmodifiable(reminders(since: windowStart)),
  );

  /// What falls due from [since] (today unless given) to [days] days
  /// from today, soonest first: each day of an active recurring item the
  /// recurring service counts as not yet booked (a day let go is not),
  /// and each card's payment still owed.
  List<Reminder> reminders({
    int days = ReminderTiming.horizonDays,
    DateTime? since,
  }) {
    final first = since ?? today;
    final last = today.add(Duration(days: days));
    bool within(DateTime d) => !d.isBefore(first) && !d.isAfter(last);
    String key(String kind, String id, DateTime d) =>
        '$kind:$id:${d.year}-${d.month}-${d.day}';
    final found = <Reminder>[];
    for (final r in recurring.all) {
      final unposted = recurringService.unpostedDates(r, from: first, to: last);
      if (unposted.isEmpty) continue;
      final currency = account(r.account).currency;
      final amount = amountIn(r.amount, currency);
      // Paid in or taken out: its account named the same way.
      final verb = r.income ? Words.book : '扣款';
      for (final d in unposted) {
        found.add(
          Reminder(
            key: key('r', r.id, d),
            day: d,
            title: '$verb：${r.name} $amount',
            bare: '$verb：${r.name}',
            note: '定期交易，$verb帳戶：${account(r.account).name}',
            recurring: r.id,
          ),
        );
      }
    }
    for (final card in accounts.all) {
      if (card.kind != AccountKind.card || card.archived) continue;
      final (_, end, due) = statementService.statement(card);
      final owed = statementService.statementDue(card);
      if (owed <= 0 || !within(due)) continue;
      found.add(
        Reminder(
          key: key('c', card.id, end),
          day: due,
          title: '繳卡費：${card.name} ${groupDigits(owed)}',
          bare: '繳卡費：${card.name}',
          note: '${formatMd(end)} 結帳的帳單',
          daysAhead: ReminderTiming.cardWarnDays,
        ),
      );
    }
    return found..sort((a, b) => a.day.compareTo(b.day));
  }
}
