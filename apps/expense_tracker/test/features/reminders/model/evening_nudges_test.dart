import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/platform/quick_action.dart';
import 'package:expense_tracker/src/features/reminders/model/alert.dart';
import 'package:expense_tracker/src/features/reminders/model/evening_nudges.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_rules.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_settings.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;
import 'package:flutter_test/flutter_test.dart';

/// The daily nudge: on a day nothing was recorded, with what is usual.
void main() {
  final today = DateTime.utc(2026, 11, 23);
  final chosen = ReminderSettings()
    ..update(dailyNudge: true, nudgeHour: 22, nudgeMinute: 30);

  Entry spent(
    String id,
    int daysAgo, {
    String merchant = '早餐店',
    int amount = 65,
    String account = 'cash',
  }) => Entry(
    id: id,
    date: today.subtract(Duration(days: daysAgo)),
    type: EntryType.expense,
    amount: amount,
    account: account,
    category: '飲食',
    merchant: merchant,
  );

  Ledger book(List<Entry> entries, {bool oldArchived = false}) => Ledger(
    today: today,
    accounts: [
      const Account('cash', '現金', AccountKind.cash, 50000),
      Account('old', '舊帳戶', AccountKind.bank, 50000, archived: oldArchived),
    ],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  List<Alert> nudges(Ledger ledger) =>
      eveningNudges(reminderBookOf(ledger), chosen);

  test('with nothing usual, it asks, and opens 記一筆', () {
    final first = nudges(book(const [])).first;
    // At the time chosen, in the quiet hours or not.
    expect(first.at, DateTime(2026, 11, 23, 22, 30));
    expect(first.kind, ReminderKind.nudge);
    expect((first.title, first.text), ('今天記帳了嗎？', '點一下記一筆'));
    expect(first.quick, QuickAction.expense);
    final only = first.actions.single as OpenApp;
    expect((only.label, only.quick), ('記一筆', QuickAction.expense));
  });

  test('it lists what is usual, and offers to record the most usual on '
      'that day', () {
    final ledger = book([
      for (var i = 1; i <= 5; i++) spent('b$i', i),
      for (var i = 1; i <= 3; i++) spent('c$i', i, merchant: '咖啡', amount: 120),
    ]);
    final all = nudges(ledger);
    expect(all.first.text, '最近常記：早餐店 65、咖啡 120');
    for (final (days, nudge) in all.take(3).indexed) {
      final record = nudge.actions.first as RecordAgain;
      expect(record.label, '記 早餐店 65');
      expect(record.entry, startsWith('b'));
      expect(record.day, today.add(Duration(days: days)));
      expect(record.done, '記好了：早餐店 65');
      expect(record.undo, '復原');
      expect(nudge.actions.last.label, '記一筆');
    }
  });

  test('three at most, and none on an account put away', () {
    List<Entry> many(String merchant, {String account = 'cash'}) => [
      for (var i = 1; i <= 4; i++)
        spent('$merchant$i', i, merchant: merchant, account: account),
    ];
    final entries = [
      ...many('甲'),
      ...many('乙'),
      ...many('丙'),
      ...many('丁'),
      ...many('舊', account: 'old'),
      spent('舊5', 5, merchant: '舊', account: 'old'),
    ];
    final text = nudges(book(entries, oldArchived: true)).first.text;
    expect('、'.allMatches(text), hasLength(2));
    expect(text, isNot(contains('舊')));
    expect(nudges(book(entries)).first.text, contains('舊'));
  });

  test('none today once something was recorded; with 隱藏金額 on, no '
      'amount', () {
    final ledger = book([for (var i = 0; i < 4; i++) spent('b$i', i)]);
    ledger.amounts.toggle();
    final first = nudges(ledger).first;
    expect(first.at, DateTime(2026, 11, 24, 22, 30));
    expect(first.text, '最近常記：早餐店');
    expect(first.actions.first.label, '記 早餐店');
  });
}
