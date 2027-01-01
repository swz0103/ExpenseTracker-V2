import 'package:core/foundation_values.dart' show YearMonth;
import 'package:expense_tracker/src/app/lottery_mornings.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/lottery/model/lottery_numbers.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/ledger_lottery.dart';

/// What the mornings tell of the invoice lottery.
void main() {
  // 9–10 月 is drawn on 2026-11-25 and paid until 2027-03-05.
  final autumn = DrawPeriod(YearMonth(2026, 9));

  Entry bought(String id, String number, {DateTime? on}) => Entry(
    id: id,
    date: on ?? DateTime.utc(2026, 10, 3),
    type: EntryType.expense,
    amount: 120,
    account: 'cash',
    category: '飲食',
    note: '發票 $number',
  );

  Ledger book(DateTime today, List<Entry> entries) => Ledger(
    today: today,
    accounts: const [Account('cash', '現金', AccountKind.cash, 50000)],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  /// Numbers of 9–10 月: 12345678 wins the 200 of its last three digits.
  LotteryNumbers drawn() => LotteryNumbers()
    ..keep({
      autumn: WinningNumbers(
        special: '11111111',
        grand: '22222222',
        first: const ['99999678'],
        typed: false,
      ),
    });

  List<(DateTime, String)> told(Ledger ledger, LotteryNumbers numbers) => [
    for (final note in drawMornings(reminderBookOf(ledger), numbers))
      (note.day, note.line),
  ];

  test('before the numbers are here, the morning after the draw says how '
      'many invoices there are to check', () {
    final ledger = book(DateTime.utc(2026, 11, 20), [
      bought('a', 'AB12345678'),
      bought('b', 'AB87654321', on: DateTime.utc(2026, 9, 1)),
      // Of the draw after: that one is told on January 26.
      bought('c', 'AB55555555', on: DateTime.utc(2026, 11, 2)),
    ]);
    expect(told(ledger, LotteryNumbers()), [
      (DateTime.utc(2026, 11, 26), '9–10 月發票開獎了，有 2 張可以對'),
    ]);
  });

  test('with no invoice of the period there is nothing to tell', () {
    expect(
      told(book(DateTime.utc(2026, 11, 20), const []), LotteryNumbers()),
      isEmpty,
    );
  });

  test('won: told the morning after the draw, and a week before the last '
      'day to claim', () {
    final ledger = book(DateTime.utc(2026, 11, 25), [
      bought('a', 'AB12345678'),
      bought('b', 'AB87654321'),
    ]);
    expect(told(ledger, drawn()), [
      (DateTime.utc(2026, 11, 26), '發票中獎 200，領到 3/5'),
      (DateTime.utc(2027, 2, 26), '發票獎金 200 只能領到 3/5'),
    ]);
    ledger.amounts.toggle();
    expect(
      [for (final (_, line) in told(ledger, drawn())) line],
      ['發票中獎，領到 3/5', '發票獎金只能領到 3/5'],
    );
  });

  test('a last day that is a day off is told as the next working day', () {
    // 5 September 2026 is a Saturday: 3–4 月 is paid until Monday the 7th.
    final spring = DrawPeriod(YearMonth(2026, 3));
    final numbers = LotteryNumbers()
      ..keep({
        spring: WinningNumbers(
          special: '11111111',
          grand: '22222222',
          first: const ['99999678'],
        ),
      });
    final ledger = book(DateTime.utc(2026, 8, 20), [
      bought('a', 'AB12345678', on: DateTime.utc(2026, 4, 2)),
    ]);
    expect(told(ledger, numbers).last, (
      DateTime.utc(2026, 8, 31),
      '發票獎金 200 只能領到 9/7',
    ));
  });

  test('nothing won, nothing told', () {
    final ledger = book(DateTime.utc(2026, 11, 25), [
      bought('b', 'AB87654321'),
    ]);
    expect(told(ledger, drawn()), isEmpty);
  });

  test('the week before is told in January and February still, and not once '
      'it is past', () {
    final entries = [bought('a', 'AB12345678')];
    expect(
      told(book(DateTime.utc(2027, 2, 26), entries), drawn()).last.$1,
      DateTime.utc(2027, 2, 26),
    );
    expect(told(book(DateTime.utc(2027, 2, 27), entries), drawn()), isEmpty);
  });
}
