import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_lottery/src/calc/period_check.dart';
import 'package:ledger_lottery/src/calc/winning_numbers.dart';

import '../support/fake_book.dart';

void main() {
  List<LotteryInvoice> read(List<Entry> entries, {DateTime? on}) =>
      invoicesOf(entries, on ?? today, numberIn: numberOf);

  group('the invoices of a period', () {
    test('those with a number, the latest first, then by number', () {
      final invoices = read([
        bought('AA00000001', day: 3),
        bought('', day: 9),
        bought('CC00000003', day: 8),
        bought('BB00000002', day: 8),
      ]);
      expect(
        [for (final i in invoices) i.number],
        ['BB00000002', 'CC00000003', 'AA00000001'],
      );
    });

    test('one split into several entries is one invoice, for their sum', () {
      final invoice = read([
        bought('AA00000001', amount: 300, shop: '全聯'),
        bought('AA00000001', amount: 50),
      ]).single;
      expect(invoice.spent, 350);
      expect(invoice.shop, '全聯');
      expect(invoice.entry, invoice.entries.first);
      expect(invoice.entries, hasLength(2));
      expect(invoice.digits, '00000001');
    });

    test('none still to come, and only spending', () {
      expect(
        read([bought('AA00000001', day: 8)], on: DateTime.utc(2026, 9, 7)),
        isEmpty,
      );
      expect(
        read([bought('AA00000001', day: 8)], on: DateTime.utc(2026, 9, 8)),
        hasLength(1),
      );
      expect(read([bought('AA00000001', type: EntryType.income)]), isEmpty);
    });
  });

  group('held against the numbers', () {
    final invoices = read([
      bought('AA10180005', day: 12),
      bought('AB55555555', day: 11),
      bought('AC10186005', day: 10),
      bought('AD10180017', day: 9),
    ]);

    test('the largest prize first, the latest among the same', () {
      final check = PeriodCheck(autumn, invoices, autumnNumbers);
      expect(check.isChecked, isTrue);
      expect(
        [for (final w in check.wins) (w.invoice.number, w.prize)],
        [
          ('AC10186005', Prize.fifth),
          ('AA10180005', Prize.sixth),
          ('AD10180017', Prize.sixth),
        ],
      );
      expect([for (final i in check.lost) i.number], ['AB55555555']);
      expect(check.won, 1400);
    });

    test('the latest first however many there are of the same', () {
      final many = read([
        for (var i = 0; i < 60; i++)
          bought('ZZ${'$i'.padLeft(4, '9')}1005', day: 1 + i % 30),
      ]);
      final check = PeriodCheck(autumn, many, autumnNumbers);
      expect(
        [for (final w in check.wins) w.invoice.number],
        [for (final i in many) i.number],
      );
    });

    test('nothing is told of any while there are no numbers', () {
      final check = PeriodCheck(autumn, invoices, null);
      expect(check.isChecked, isFalse);
      expect(check.wins, isEmpty);
      expect(check.lost, isEmpty);
      expect(check.won, 0);
      expect(check.invoices, hasLength(4));
    });
  });
}
