import 'package:expense_tracker/src/app/ledger_import_reads.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/import_export/model/ledger_imports.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/ledger_import_export.dart' hide addImport;

// A whole book exported and read into an empty one: each account is made
// of the kind it was, and the lines that need their kind stay whole.

Ledger _book(List<Account> accounts, [List<Entry> entries = const []]) =>
    Ledger(
      today: DateTime.utc(2026, 12, 31),
      accounts: accounts,
      entries: entries,
      categories: starterCategories(),
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );

Ledger _empty() => _book(const [Account('cash', '現金', AccountKind.cash, 0)]);

void main() {
  test('a card\'s instalments, a loan\'s interest and a friend\'s debt come '
      'back whole', () {
    final from = _book(
      const [
        Account('bank', '台新 Richart', AccountKind.bank, 50000),
        Account('cube', 'CUBE', AccountKind.card, 0, closingDay: 20, dueDay: 5),
        Account('amy', 'Amy', AccountKind.receivable, 0),
        Account('home', '青年安心成家', AccountKind.loan, -5000000, dueDay: 1),
      ],
      [
        Entry(
          id: 'a',
          date: DateTime.utc(2026, 11),
          type: EntryType.expense,
          amount: 12000,
          account: 'cube',
          category: '飲食日常',
          installments: 12,
        ),
        TransferDrafts.between(
          id: 'b',
          date: DateTime.utc(2026, 11, 2),
          from: 'bank',
          to: 'amy',
          amount: 500,
        ),
        TransferDrafts.between(
          id: 'c',
          date: DateTime.utc(2026, 11, 3),
          from: 'bank',
          to: 'home',
          amount: 12000,
          fee: 8000,
          feeAs: interestCategory,
          loanPeriod: 3,
        ),
      ],
    );
    final to = _empty();
    final found = importCsv(
      importBookOf(to),
      toCsv(from.accounts.resolve, from.entries.all),
      fallback: 'cash',
    );
    expect(found.problems, isEmpty);
    addImport(to.entryCommands, found);
    expect(
      {for (final a in to.accounts.all) a.name: a.kind},
      {
        '現金': AccountKind.cash,
        for (final a in from.accounts.all) a.name: a.kind,
      },
    );
    expect(to.entries.byId('a')!.installments, 12);
    expect(
      [for (final (e, v) in to.reportService.owedBy('amy')) (e.id, v)],
      [('b', 500)],
    );
    final repaid = to.entries.byId('c')!;
    expect((repaid.fee, repaid.feeAs, repaid.loanPeriod), (8000, '利息', 3));
  });

  test('instalments on an account that is no card are said, never dropped '
      'unsaid', () {
    final found = importCsv(
      importBookOf(_empty()),
      '日期,類型,金額,帳戶,分類,分期\n'
      '2026-11-01,支出,12000,CUBE,飲食日常,12\n'
      '2026-11-02,支出,300,CUBE,飲食日常,1\n'
      '2026-11-03,支出,300,CUBE,飲食日常,\n'
      '2026-11-04,收入,300,CUBE,薪資收入,6\n',
      fallback: 'cash',
    );
    expect(found.problems, ['第 2 行：帳戶「CUBE」不是信用卡，不能分期；先新增這張信用卡再匯入']);
    expect([for (final e in found.entries) e.installments], [0, 0, 0]);
  });
}
