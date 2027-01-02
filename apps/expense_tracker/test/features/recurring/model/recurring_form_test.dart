import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/category_refs.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_fields.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/recurring_json.dart';
import 'package:expense_tracker/src/core/messages/flow_messages.dart';
import 'package:expense_tracker/src/features/recurring/model/recurring_form.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  Ledger book() => Ledger(
    today: DateTime.utc(2026, 10, 4),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 5000),
      Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
    ],
    categories: [
      Category('居家', 'home', 0xFF5B8DB0),
      Category('薪資', 'income', 0xFF5C9A83, income: true),
    ],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  test('the values a form holds tell a choice taken back from a '
      'change', () {
    final form = RecurringForm(book());
    final opened = form.fields;
    form
      ..amount = 300
      ..auto = true;
    expect(form.fields, isNot(opened));
    form
      ..amount = 0
      ..auto = false;
    expect(form.fields, opened);
    form.end = DateTime.utc(2027, 1, 1);
    expect(form.fields, isNot(opened));
  });

  test(
    'a new item needs an amount; without a name it takes the category\'s',
    () {
      final unnamed = book();
      final quiet = RecurringForm(unnamed)..amount = 500;
      expect(quiet.save(), isTrue);
      expect(unnamed.recurring.all.single.name, '居家');

      final ledger = book();
      final form = RecurringForm(ledger);
      expect(form.problem, '請輸入金額');
      form.name = '房租';
      form.amount = 15000;
      expect(form.save(), isTrue);
      final item = ledger.recurring.all.single;
      expect((item.name, item.amount, item.category), ('房租', 15000, '居家'));
      expect(item.day, 4);
    },
  );

  test(
    'income takes an income category; another currency clears the amount',
    () {
      final form = RecurringForm(book())
        ..amount = 300
        ..setIncome(true);
      expect(form.category, '薪資');
      form.setAccount('usd');
      expect(form.amount, 0);
      expect(form.currency, 'USD');
    },
  );

  test('an end before the start is refused, in the rule\'s words', () {
    final form = RecurringForm(book())..amount = 500;
    form.end = form.start.subtract(const Duration(days: 1));
    expect(form.problem, '結束日不能早於開始日');
    expect(form.save(), isFalse);
  });

  test('payments are at least one step apart', () {
    final form = RecurringForm(book())..step(-1);
    expect(form.every, 1);
    form
      ..step(1)
      ..step(1);
    expect(form.every, 3);
    expect(form.rhythm, '每 3 個月 4 日');
  });

  test('the day of the month moves the start to the next such day', () {
    final form = RecurringForm(book())..start = DateTime.utc(2026, 10, 20);
    form.setDayOfMonth(25);
    expect(form.start, DateTime.utc(2026, 10, 25));
    form.setDayOfMonth(5);
    expect(form.start, DateTime.utc(2026, 11, 5));
    // November has no 31st: December's.
    form.setDayOfMonth(31);
    expect(form.start, DateTime.utc(2026, 12, 31));
  });

  test('an item of every third month stays in its months when its day '
      'moves', () {
    Recurring kept(int every) => Recurring(
      id: 'r',
      name: '水費',
      amount: 900,
      day: 10,
      account: 'bank',
      category: '居家',
      every: every,
      start: DateTime.utc(2026, 1, 10),
    );
    final form = RecurringForm(book(), old: kept(3))..setDayOfMonth(5);
    // January, April, July and October, not February.
    expect(form.start, DateTime.utc(2026, 4, 5));
    form.setDayOfMonth(20);
    expect(form.start, DateTime.utc(2026, 4, 20));
    // The first of its months with a 31st: July.
    form.setDayOfMonth(31);
    expect(form.start, DateTime.utc(2026, 7, 31));
    // Every month, or another rhythm chosen first: the next such day.
    final monthly = RecurringForm(book(), old: kept(1))..setDayOfMonth(5);
    expect(monthly.start, DateTime.utc(2026, 2, 5));
    final second = RecurringForm(book(), old: kept(3))
      ..step(-1)
      ..setDayOfMonth(5);
    expect(second.start, DateTime.utc(2026, 2, 5));
  });

  test('a yearly month picked holds the start\'s day to each year\'s '
      'month', () {
    final form = RecurringForm(book())..start = DateTime.utc(2027, 3, 31);
    // February 2027 has 28 days: 28 Feb 2027 is before 31 Mar 2027, so
    // the next February, 2028, which has 29: the 31st held to the 29th.
    form.setMonthOfYear(2);
    expect(form.start, DateTime.utc(2028, 2, 29));
    // From 15 Mar 2027: April's 15th is after it, January's before.
    form.start = DateTime.utc(2027, 3, 15);
    form.setMonthOfYear(4);
    expect(form.start, DateTime.utc(2027, 4, 15));
    form.start = DateTime.utc(2027, 3, 15);
    form.setMonthOfYear(1);
    expect(form.start, DateTime.utc(2028, 1, 15));
    // From 31 Jan 2027, the same year's April: the 31st held to the 30th.
    form.start = DateTime.utc(2027, 1, 31);
    form.setMonthOfYear(4);
    expect(form.start, DateTime.utc(2027, 4, 30));
  });

  test('months tried one after another keep the day chosen', () {
    final form = RecurringForm(book())..start = DateTime.utc(2027, 3, 31);
    form.setMonthOfYear(2);
    // As above: the 31st held to 29 Feb 2028.
    expect(form.start, DateTime.utc(2028, 2, 29));
    form.setMonthOfYear(3);
    // March 2028 has 31 days; 31 Mar 2028 is after 29 Feb 2028.
    expect(form.start, DateTime.utc(2028, 3, 31));
    form.setMonthOfYear(4);
    // April has 30 days: the 31st held to 30 Apr 2028.
    expect(form.start, DateTime.utc(2028, 4, 30));
    // A day picked on the calendar is the one held from then on.
    form.start = DateTime.utc(2028, 4, 15);
    form.setMonthOfYear(5);
    expect(form.start, DateTime.utc(2028, 5, 15));
  });

  test('the weekday moves the start to the next such day', () {
    // 2026-10-20 is a Tuesday.
    final form = RecurringForm(book())..start = DateTime.utc(2026, 10, 20);
    form.setWeekday(5);
    expect(form.start, DateTime.utc(2026, 10, 23));
    form.setWeekday(5);
    expect(form.start, DateTime.utc(2026, 10, 23));
    form.setWeekday(1);
    expect(form.start, DateTime.utc(2026, 10, 26));
  });

  test('the chosen category is always among those offered', () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: [
        for (final n in ['飲食', '交通', '居家', '娛樂', '醫療', '教育', '其他'])
          Category(n, 'other', 0xFF000000),
      ],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = RecurringForm(ledger);
    final usual = [for (final c in form.categoryChoices) c.name];
    expect(usual, hasLength(5));
    expect(usual, contains(form.category));

    // One not among the usual takes the first place; the last gives way.
    form.category = '其他';
    expect(
      [for (final c in form.categoryChoices) c.name],
      ['其他', ...usual.take(4)],
    );
  });

  test('the strip names only what differs from the defaults', () {
    final form = RecurringForm(book())..start = DateTime.utc(2026, 10, 5);
    expect(form.notes, ['10/5 起', '手動入帳']);
    form
      ..auto = true
      ..end = DateTime.utc(2027, 3, 5)
      ..active = false;
    expect(form.notes, ['10/5 起', '到期自動入帳', '到 2027/3/5', '已暫停']);
  });

  group('the start and the days', () {
    test('an item from before starts, saved unchanged, keeps no start '
        'and so its days', () {
      final ledger = book();
      const old = Recurring(
        id: 'old',
        name: '房租',
        amount: 9000,
        day: 25,
        account: 'bank',
        category: '居家',
      );
      ledger.recurringCommands.saveRecurring(old);
      expect(RecurringForm(ledger, old: old).save(), isTrue);
      final kept = ledger.recurring.all.single;
      expect((kept.start, kept.day), (null, 25));
      // Changing its rhythm gives it the start shown.
      final form = RecurringForm(ledger, old: kept)..step(1);
      expect(form.save(), isTrue);
      expect(ledger.recurring.all.single.start, DateTime.utc(2026, 10, 25));
    });

    test("moving a new item's start moves its day until a day is "
        'chosen', () {
      final form = RecurringForm(book());
      form.start = DateTime.utc(2026, 10, 20);
      expect(form.day, 20);
      form.setDayOfMonth(10);
      // The 10th after the 20th: November 10.
      expect((form.day, form.start), (10, DateTime.utc(2026, 11, 10)));
      form.start = DateTime.utc(2026, 12, 1);
      expect(form.day, 10);
      expect(form.rhythm, '每月 10 日');
    });
  });

  test('an item saved through its form with nothing touched keeps '
      'every field it is kept with', () {
    final day = DateTime.utc(2026, 3, 5);
    final every = Recurring(
      id: 'r',
      name: '房租',
      amount: 1200,
      day: 5,
      account: 'bank',
      category: '居家',
      active: false,
      unit: RepeatUnit.year,
      every: 2,
      start: day,
      end: DateTime.utc(2027, 3, 5),
      income: true,
      merchant: '房東',
      auto: true,
      skipped: {DateTime.utc(2026, 5, 5)},
      byHand: {DateTime.utc(2026, 7, 5)},
      openFrom: day,
      firstDue: DateTime.utc(2026, 3),
      movedBack: DateTime.utc(2026, 2),
      earlierDays: {DateTime.utc(2026, 3, 1)},
      scheduledFrom: day,
    );
    final refs = CategoryRefs(book().categories.all);
    final kept = recurringToJson(every, refs);
    // Every field a recurring item is kept with is set above, so one added
    // later fails here until it is set, and then until the form keeps it.
    expect(
      recordFields['recurring']!.difference({
        ...kept.keys,
        ...recurringToJson(every).keys,
      }),
      isEmpty,
      reason: 'set every field in this test',
    );
    final saved = RecurringForm(book(), old: every).build();
    expect(recurringToJson(saved, refs), kept);
    expect(recurringToJson(saved), recurringToJson(every));
  });

  test('a book with no open account opens the form, which asks for one '
      'rather than failing', () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [
        Account('old', '舊帳戶', AccountKind.bank, 0, archived: true),
      ],
      categories: [Category('居家', 'home', 0xFF5B8DB0)],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = RecurringForm(ledger)..amount = 500;
    expect(form.problem, FlowWords.needAccountBody);
    expect(form.save(), isFalse);
    expect(ledger.recurring.all, isEmpty);
  });
}
