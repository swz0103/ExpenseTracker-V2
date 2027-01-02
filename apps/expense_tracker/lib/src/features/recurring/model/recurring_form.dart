// Exception to models take what they use: the recurring form is the
// page's state, across accounts, categories, entries and commands.

import 'package:design/words/status_words.dart';

import '../../../core/ledger/ledger.dart';

import 'package:ledger_recurring/ledger_recurring.dart' show rhythmOf;

import 'package:design/display/date.dart';

import '../../../core/messages/flow_messages.dart';
import '../../../core/messages/validation_messages.dart';

import 'dart:math' show min;

import 'package:core/time/month_arithmetic.dart' show daysInMonth;
import 'package:core/time/utc_days.dart';

/// What the form of a recurring item holds while it is filled in: a new
/// item, or the changes to [old]. The screen only shows it.
final class RecurringForm {
  RecurringForm(this.ledger, {this.old})
    : name = old?.name ?? '',
      income = old?.income ?? false,
      amount = old?.amount ?? 0,
      // None in a book with no open account: the form asks for one
      // ([problem]) rather than failing to open.
      account = old?.account ?? ledger.accounts.open.firstOrNull?.id ?? '',
      unit = old?.unit ?? RepeatUnit.month,
      every = old?.every ?? 1,
      end = old?.end,
      active = old?.active ?? true,
      auto = old?.auto ?? false {
    category = old?.category ?? _firstCategory(false);
    _from = _opened = _firstDay();
    day = old?.day ?? _from.day;
    _yearDay = _from.day;
  }

  final Ledger ledger;

  /// Every value as typed or chosen, to tell whether the form changed
  /// since it opened: a choice made and taken back is no
  /// change.
  List<Object?> get fields => [
    name,
    income,
    amount,
    category,
    account,
    unit,
    every,
    start,
    day,
    end,
    active,
    auto,
  ];

  /// The item being changed; null for a new one.
  final Recurring? old;

  String name;
  bool income;
  int amount;
  late String category;
  String account;
  RepeatUnit unit;
  int every;

  /// From when it falls due; a new item from the day it is made.
  DateTime get start => _from;
  late DateTime _from;

  /// Moving the start of an item whose day of the month is chosen keeps
  /// that day; a new item's follows the start until one is chosen.
  set start(DateTime value) {
    _yearDay = value.day;
    _move(value);
  }

  /// Moves the start without choosing [_yearDay] again.
  void _move(DateTime value) {
    _from = value;
    if (old == null && !_dayChosen) day = value.day;
  }

  /// The day of the month a yearly item is held from: the start's as the
  /// form opened or as last chosen, not as [setMonthOfYear] shortened it
  /// for a shorter month.
  late int _yearDay;

  /// The day of the month a monthly item falls due, set by
  /// [setDayOfMonth].
  late int day;

  /// Whether [setDayOfMonth] chose [day].
  var _dayChosen = false;

  /// The start the form opened with.
  late final DateTime _opened;
  DateTime? end;
  bool active;

  /// Booked by itself on its day rather than confirmed each time.
  bool auto;

  String _firstCategory(bool income) {
    final choices = ledger.categories.forEntries(income: income);
    return choices.isEmpty ? '' : choices.first.name;
  }

  /// When the item starts: as set, or this month on its day for an item
  /// saved before items had a start.
  DateTime _firstDay() {
    final item = old;
    if (item == null) return ledger.today;
    final start = item.start;
    if (start != null) return start;
    final today = ledger.today;
    return DateTime.utc(today.year, today.month, item.day);
  }

  /// The currency of the account it is paid from or into.
  String get currency => ledger.account(account).currency;

  /// The categories offered under the card: the five of its side used
  /// most lately ([NameService.categoriesByUse], as the composer offers
  /// them), with the one chosen first in place of the last when it is not
  /// among them, so the choice is always in sight.
  List<Category> get categoryChoices {
    final usual = [
      for (final name
          in ledger.nameService.categoriesByUse(income: income).take(5))
        ledger.category(name),
    ];
    if (category.isNotEmpty &&
        usual.isNotEmpty &&
        !usual.any((c) => c.name == category)) {
      usual
        ..removeLast()
        ..insert(0, ledger.category(category));
    }
    return usual;
  }

  /// What differs from a new item's defaults, as the strip under the
  /// categories shows it: when it starts, how it is booked, an end and
  /// whether it is paused.
  List<String> get notes => [
    '${formatDay(start, today: ledger.today)} 起',
    auto ? '到期自動入帳' : '手動入帳',
    if (end case final end?) '到 ${formatDay(end, today: ledger.today)}',
    if (!active) StatusWords.paused,
  ];

  /// Moves between spending and income, with that side's first category.
  void setIncome(bool value) {
    income = value;
    category = _firstCategory(value);
  }

  /// Another account: an amount in another currency means something
  /// else, so it starts again.
  void setAccount(String id) {
    if (ledger.account(id).currency != currency) amount = 0;
    account = id;
  }

  /// One step more or fewer between payments, never below one.
  void step(int by) {
    if (every + by >= 1) every += by;
  }

  /// Paid on day [day] of the month: the start moves to the first such
  /// day on or after it (a 31st waits for a month that has one). One of
  /// every few months keeps the months it was kept with: moved from 10
  /// January to the 5th, every third month, it stays January's and
  /// April's, not February's.
  void setDayOfMonth(int day) {
    this.day = day;
    _yearDay = day;
    _dayChosen = true;
    final apart = old?.unit == RepeatUnit.month && old?.every == every
        ? every
        : 1;
    for (var k = 0; k < 12 * apart; k += apart) {
      final month = monthStart(start, k);
      final candidate = DateTime.utc(month.year, month.month, day);
      if (candidate.month != month.month) continue;
      if (!candidate.isBefore(start) || k > 0) {
        _from = candidate;
        return;
      }
    }
  }

  /// Paid each year in [month]: on the day chosen ([_yearDay]), held to
  /// the month's last day, the first such on or after the start. That
  /// day stays what each year is held from: from 31
  /// March 2027, February is 28 February 2027, before the start, so 29
  /// February 2028; March after it is 31 March 2028, never the 29th
  /// carried on.
  void setMonthOfYear(int month) {
    DateTime inYear(int year) =>
        DateTime.utc(year, month, min(_yearDay, daysInMonth(year, month)));
    final first = inYear(start.year);
    _move(first.isBefore(dayOf(start)) ? inYear(start.year + 1) : first);
  }

  /// Paid on [weekday] (1 Monday … 7 Sunday): the start moves to the
  /// first such day on or after it.
  void setWeekday(int weekday) {
    final ahead = (weekday - start.weekday) % 7;
    start = DateTime.utc(start.year, start.month, start.day + ahead);
  }

  /// Why the item cannot be saved yet; null when it can: the ledger's
  /// write rules, which the save asks again.
  String? get problem {
    if (account.isEmpty) return FlowWords.needAccountBody;
    final found = recurringIssues(
      amount: amount,
      every: every,
      day: _day,
      start: start,
      end: end,
      currency: currency,
    );
    return found.isEmpty ? null : validationMessage(found.first);
  }

  /// The day of the month it is kept falling due on: [day] for a monthly
  /// item, the start's for the rest.
  int get _day => unit == RepeatUnit.month ? day : start.day;

  /// The start it is kept with: none for an item from before items had
  /// one whose rhythm was left as it was, so saving it unchanged does not
  /// move its days.
  DateTime? get _keptStart {
    final item = old;
    final untouched =
        item != null &&
        item.start == null &&
        start == _opened &&
        unit == item.unit &&
        every == item.every &&
        day == item.day;
    return untouched ? null : start;
  }

  /// The item as the form now stands.
  Recurring build() => Recurring(
    id: old?.id ?? ledger.newId(),
    // Left without a name, it is called by its category.
    name: name.trim().isEmpty ? category : name.trim(),
    amount: amount,
    day: _day,
    account: account,
    category: category,
    active: active,
    unit: unit,
    every: every,
    start: _keptStart,
    end: end,
    income: income,
    merchant: old?.merchant ?? '',
    auto: auto,
    skipped: old?.skipped ?? const {},
    byHand: old?.byHand ?? const {},
    openFrom: old?.openFrom,
    firstDue: old?.firstDue,
    // Worked out from its bookings, never chosen here.
    movedBack: old?.movedBack,
    // As is its schedule before a change, by the save.
    earlierDays: old?.earlierDays ?? const {},
    scheduledFrom: old?.scheduledFrom,
  );

  /// How often it comes, such as 每月 5 日.
  String get rhythm => rhythmOf(
    Recurring(
      id: '',
      name: '',
      amount: 0,
      day: _day,
      account: '',
      category: '',
      unit: unit,
      every: every,
      start: start,
    ),
  );

  /// Writes the item to the ledger; false when it cannot be saved.
  bool save() {
    if (problem != null) return false;
    ledger.recurringCommands.saveRecurring(build());
    return true;
  }
}
