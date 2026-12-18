import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a batch recategorises only plain entries of the same kind', () {
    final ledger = demoLedger();
    final month = ledger.entries.inMonth(ledger.today.year, ledger.today.month);
    final picked = month.take(8).toList();
    final fits = [
      for (final e in picked)
        if (e.type == EntryType.expense &&
            !e.isRefund &&
            e.parts.isEmpty &&
            e.category != '居家生活')
          e,
    ];
    final before = ledger.reportService.expense(
      ledger.today.year,
      ledger.today.month,
    );
    expect(ledger.entryCommands.recategorize(picked, '居家生活'), fits.length);
    expect(
      ledger.reportService.expense(ledger.today.year, ledger.today.month),
      before,
    );
    for (final e in fits) {
      final now = ledger.entries.all.firstWhere(
        (x) => x.date == e.date && x.amount == e.amount && x.note == e.note,
      );
      expect(now.category, '居家生活');
    }
  });

  test('a batch moves spending between accounts of one currency', () {
    final ledger = demoLedger();
    final spent = [
      for (final e in ledger.entries.inMonth(
        ledger.today.year,
        ledger.today.month,
      ))
        if (e.type == EntryType.expense &&
            e.account == 'bank' &&
            e.installments == 0 &&
            !e.isRefund &&
            ledger.entryQueryService.refundable(e) == e.amount)
          e,
    ];
    expect(spent, isNotEmpty);
    final bank = ledger.balanceService.balance('bank');
    final cash = ledger.balanceService.balance('cash');
    final total = spent.fold(0, (sum, e) => sum + e.amount);
    expect(ledger.entryCommands.moveToAccount(spent, 'cash'), spent.length);
    expect(ledger.balanceService.balance('bank'), bank + total);
    expect(ledger.balanceService.balance('cash'), cash - total);
  });

  test('R159-2: a batch counts the picked spending moved, not the shares '
      'paid in it for others that move with it', () {
    final ledger = demoLedger();
    final person = ledger.accounts.open.firstWhere(
      (a) => a.kind == AccountKind.receivable,
    );
    final today = ledger.today;
    Entry paid(String id, String group) => Entry(
      id: id,
      date: today,
      type: EntryType.expense,
      amount: 600,
      account: 'bank',
      category: ledger.categories.forEntries(income: false).first.name,
      group: group,
    );
    Entry lent(String id, String group) => Entry(
      id: id,
      date: today,
      type: EntryType.transfer,
      amount: 400,
      account: 'bank',
      to: person.id,
      category: '',
      group: group,
    );
    ledger.entryCommands.addAll([
      paid('a-paid', 'ga'),
      lent('a-lent', 'ga'),
      paid('b-paid', 'gb'),
      lent('b-lent', 'gb'),
    ]);
    // One picked spending written with a share: 1, not 2 (which 紀錄 told
    // as 已改帳戶 2 筆，其餘 -1 筆不適用).
    expect(
      ledger.entryCommands.moveToAccount([
        ledger.entries.byId('a-paid')!,
      ], 'cash'),
      1,
    );
    expect(ledger.entries.byId('a-lent')!.account, 'cash');
    // A share picked on its own (as a list narrowed to the person shows
    // it) is no spending to move: 1 of the 2 picked.
    expect(
      ledger.entryCommands.moveToAccount([
        ledger.entries.byId('b-paid')!,
        ledger.entries.byId('a-lent')!,
      ], 'home-cash'),
      1,
    );
    expect(ledger.entries.byId('b-lent')!.account, 'home-cash');
  });
}
