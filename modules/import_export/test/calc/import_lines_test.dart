import 'package:domain/data_exchange.dart' show LineKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/calc/import_lines.dart';

Entry spent(String id, int day, {int amount = 100, String note = ''}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: EntryType.expense,
  amount: amount,
  account: 'bank',
  category: '飲食',
  note: note,
);

void main() {
  test('an account named in a file is told by its words (review 53 7)', () {
    expect(accountKindNamed('零錢包'), AccountKind.cash);
    expect(accountKindNamed('台新金融卡'), AccountKind.bank);
    expect(accountKindNamed('玉山信用卡'), AccountKind.card);
    expect(accountKindNamed('悠遊卡'), AccountKind.wallet);
    expect(accountKindNamed('LINE Pay'), AccountKind.wallet);
    expect(accountKindNamed('國泰世華卡'), AccountKind.card);
    expect(accountKindNamed('房貸'), AccountKind.loan);
    expect(accountKindNamed('代墊小明'), AccountKind.receivable);
    expect(accountKindNamed('郵局'), AccountKind.bank);
  });

  test('a negative amount turns a named kind round; in a signed file a '
      'positive 支出 is spending taken back (D139)', () {
    expect(lineKindRead(LineKind.expense, 100), LineKind.expense);
    expect(lineKindRead(LineKind.expense, -100), LineKind.refund);
    expect(lineKindRead(LineKind.income, -100), LineKind.expense);
    expect(lineKindRead(LineKind.income, 100), LineKind.income);
    expect(lineKindRead(LineKind.transfer, -100), LineKind.transfer);
    expect(
      lineKindRead(LineKind.expense, -100, signed: true),
      LineKind.expense,
    );
    expect(lineKindRead(LineKind.expense, 100, signed: true), LineKind.refund);
    expect(lineKindRead(null, null), isNull);
    expect(lineKindRead(null, 0), isNull);
    expect(lineKindRead(null, -5), LineKind.expense);
    expect(lineKindRead(null, 5), LineKind.income);
  });

  test('a file is signed only on evidence: at least 3 negative 支出 and '
      'more than half (D140); a tie is plain; the flip swaps', () {
    expect(signedSpendingAtLeast, 3);
    expect(SpendingSigns.of(0, 0), SpendingSigns.none);
    expect(SpendingSigns.of(2, 2), SpendingSigns.plain);
    expect(SpendingSigns.of(3, 3), SpendingSigns.signed);
    expect(SpendingSigns.of(3, 6), SpendingSigns.plain);
    expect(SpendingSigns.of(4, 7), SpendingSigns.signed);
    expect(SpendingSigns.none.flipped, SpendingSigns.none);
    expect(SpendingSigns.plain.flipped, SpendingSigns.signed);
    expect(SpendingSigns.signed.flipped, SpendingSigns.plain);
  });

  test(
    'the same entries of a month are counted, each a line (review 4 F10)',
    () {
      final book = [
        spent('a', 3),
        spent('b', 3),
        spent('c', 3, amount: 99),
        spent('d', 3, note: '午餐'),
      ];
      Iterable<Entry> inMonth(int year, int month) => [
        for (final e in book)
          if (e.date.year == year && e.date.month == month) e,
      ];
      expect(sameEntryKey(spent('x', 3)), sameEntryKey(spent('y', 3)));
      expect(sameEntriesIn(inMonth, spent('x', 3)), 2);
      expect(sameEntriesIn(inMonth, spent('x', 4)), 0);
    },
  );
}
