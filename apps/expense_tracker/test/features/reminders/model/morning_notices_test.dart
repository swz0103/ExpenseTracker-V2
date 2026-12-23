import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reminders/model/alert.dart';
import 'package:expense_tracker/src/features/reminders/model/morning_notices.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_rules.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;
import 'package:flutter_test/flutter_test.dart';

/// The morning's one notice: all a day has to tell, in one.
void main() {
  final today = DateTime.utc(2026, 11, 23);
  const bank = Account('bank', '銀行', AccountKind.bank, 50000);
  const card = Account(
    'card',
    '玉山卡',
    AccountKind.card,
    0,
    closingDay: 5,
    dueDay: 27,
  );

  Recurring monthly(String id, int day) => Recurring(
    id: id,
    name: id,
    amount: 300,
    day: day,
    account: 'bank',
    category: '其他',
    start: DateTime.utc(2026, 1, day),
  );

  Ledger book({
    List<Recurring> recurring = const [],
    List<Entry> entries = const [],
  }) => Ledger(
    today: today,
    accounts: const [bank, card],
    categories: [],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: recurring,
  );

  final shoes = Entry(
    id: 'shoes',
    date: DateTime.utc(2026, 11, 1),
    type: EntryType.expense,
    amount: 1000,
    account: 'card',
    category: '購物',
  );

  Alert on(List<Alert> all, DateTime at) =>
      all.singleWhere((alert) => alert.at == at);

  test('all that falls due on a day is one notice at eight, with a button '
      'that books what recurs', () {
    final all = morningNotices(
      reminderBookOf(
        book(
          recurring: [monthly('rent', 27), monthly('gym', 27)],
          entries: [shoes],
        ),
      ),
    );
    final notice = on(all, DateTime(2026, 11, 27, 8));
    expect(notice.title, '今天 3 件事');
    expect(
      notice.text.split('\n'),
      unorderedEquals(['扣款：rent 300', '扣款：gym 300', '繳卡費：玉山卡 1,000']),
    );
    expect((notice.kind, notice.tag), (ReminderKind.due, 'due:2026-11-27'));
    final [books as BookItems, look as OpenApp] = notice.actions;
    expect(books.label, '全部入帳');
    expect(
      books.items,
      unorderedEquals([
        ('rent', DateTime.utc(2026, 11, 27)),
        ('gym', DateTime.utc(2026, 11, 27)),
      ]),
    );
    expect((look.label, look.quick), ('看一下', null));
  });

  test('a card payment is told two days ahead too, with nothing to book', () {
    final all = morningNotices(reminderBookOf(book(entries: [shoes])))
      ..sort((a, b) => a.at.compareTo(b.at));
    expect(
      [for (final a in all) (a.at, a.text)],
      [
        (DateTime(2026, 11, 25, 8), '2 天後 繳卡費：玉山卡 1,000'),
        (DateTime(2026, 11, 27, 8), '繳卡費：玉山卡 1,000'),
      ],
    );
    for (final alert in all) {
      expect([for (final a in alert.actions) a.label], ['看一下']);
    }
  });

  test('one thing to book is confirmed, not 全部', () {
    final all = morningNotices(
      reminderBookOf(book(recurring: [monthly('rent', 25)])),
    );
    expect(on(all, DateTime(2026, 11, 25, 8)).actions.first.label, '確認入帳');
  });

  test('days gone by still open are one notice, of the latest of them', () {
    final all = morningNotices(
      reminderBookOf(
        book(recurring: [monthly('rent', 17), monthly('gym', 20)]),
      ),
    );
    final late = [
      for (final a in all)
        if (a.at.isBefore(DateTime(2026, 11, 23))) a,
    ].single;
    expect(late.at, DateTime(2026, 11, 20, 8));
    expect(late.title, '還有 2 件沒處理');
    expect(late.text, '扣款：rent 300（11/17）\n扣款：gym 300（11/20）');
    expect(late.tag, 'due:2026-11-20');
    expect((late.actions.first as BookItems).items, [
      ('rent', DateTime.utc(2026, 11, 17)),
      ('gym', DateTime.utc(2026, 11, 20)),
    ]);
  });

  test('something else to tell joins the morning of its day; one of a day '
      'gone by is let go', () {
    final all = morningNotices(
      reminderBookOf(book(recurring: [monthly('rent', 26)])),
      notes: [
        (day: DateTime.utc(2026, 11, 26), line: '開獎了'),
        (day: DateTime.utc(2026, 11, 28), line: '別的事'),
        (day: DateTime.utc(2026, 11, 22), line: '昨天的事'),
      ],
    );
    expect(on(all, DateTime(2026, 11, 26, 8)).text, '扣款：rent 300\n開獎了');
    final alone = on(all, DateTime(2026, 11, 28, 8));
    expect((alone.title, alone.text), ('今天 1 件事', '別的事'));
    expect([for (final a in alone.actions) a.label], ['看一下']);
    expect(all.any((a) => a.text.contains('昨天的事')), isFalse);
  });

  test('six things are listed and the rest counted; all are booked', () {
    final all = morningNotices(
      reminderBookOf(
        book(recurring: [for (var i = 0; i < 8; i++) monthly('r$i', 25)]),
      ),
    );
    final notice = on(all, DateTime(2026, 11, 25, 8));
    final lines = notice.text.split('\n');
    expect(notice.title, '今天 8 件事');
    expect(lines, hasLength(7));
    expect(lines.last, '還有 2 件');
    expect((notice.actions.first as BookItems).items, hasLength(8));
  });

  test('with 隱藏金額 on, no line names an amount', () {
    final ledger = book(recurring: [monthly('rent', 27)], entries: [shoes]);
    ledger.amounts.toggle();
    final all = morningNotices(reminderBookOf(ledger));
    expect(all, isNotEmpty);
    for (final alert in all) {
      expect(alert.text, isNot(contains(RegExp('300|1,000'))));
    }
  });
}
