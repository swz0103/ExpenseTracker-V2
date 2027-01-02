import 'package:expense_tracker/src/app/ledger_budgets.dart';
import 'package:expense_tracker/src/app/ledger_captures.dart';
import 'package:expense_tracker/src/app/ledger_import_reads.dart';
import 'package:expense_tracker/src/app/review_list.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:expense_tracker/src/features/overview/model/home_widget.dart';
import 'package:expense_tracker/src/features/overview/ui/overview.dart'
    show widgetBookOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart' show draftsOf;
import 'package:ledger_import_export/ledger_import_export.dart' hide addImport;

import '../../baseline/baseline_ledger.dart';
import '../../support/captures.dart';

/// What the app files by itself, by each of its ways, in a book that
/// calls its 其他支出 otherwise: all of it under that one category, and
/// every figure of it the same.
void main() {
  Ledger book() => ledgerOf(
    today: day(2026, 12, 21),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 0),
      Account('cash', '現金', AccountKind.cash, 0),
      Account(
        'cube',
        '日常卡',
        AccountKind.card,
        0,
        lastFour: '1234',
        closingDay: 5,
        dueDay: 20,
      ),
    ],
    categories: starterCategories(),
    entries: const [],
  );

  void rename(Ledger l, String from, String to) => l.categoryCommands
      .updateCategory(from, l.category(from).copyWith(name: to));

  /// What a card's page hands 記一筆 for an annual fee, or a cashback.
  Entry cardDraft(Ledger l, EntryType type) {
    final reward = type == EntryType.income;
    return Entry(
      id: '',
      date: l.today,
      type: type,
      amount: 0,
      account: 'cube',
      category: reward ? otherIncomeCategory : feeCategory,
      mark: reward ? EntryMark.reward : EntryMark.annualFee,
    );
  }

  /// A notice of a purchase, a line of a file with no category, one with
  /// the name itself, a transfer's fee and a card's annual fee.
  void fileAll(Ledger l, String expected) {
    final captures = LedgerCaptures(l);
    l.captureCommands.hear([captureOf('a', merchant: 'QZX 商行')]);
    final draft = draftsOf(captures).single.entry;
    expect(draft.category, expected, reason: 'a notice');
    captures.book([draft]);

    final file = importCsv(
      importBookOf(l),
      '日期,類型,分類,金額,帳戶,商家\n'
      '2026-12-05,支出,,600,現金,QZY 商店\n'
      '2026-12-05,支出,其他支出,100,現金,QZZ 商店\n',
      fallback: 'bank',
    );
    expect(file.categories, isEmpty, reason: 'the book has it');
    expect([for (final e in file.entries) e.category], [expected, expected]);
    l.entryCommands.addAll(file.entries, categories: file.categories);

    l.entryCommands.add(
      Entry(
        id: 't',
        date: day(2026, 12, 6),
        type: EntryType.transfer,
        amount: 1000,
        account: 'bank',
        to: 'cash',
        category: transferCategory,
        fee: 15,
      ),
    );

    final form = ComposeForm(
      l,
      type: EntryType.expense,
      draft: cardDraft(l, EntryType.expense),
    )..setAmount(300);
    expect(form.category, expected, reason: 'the form shows it');
    l.entryCommands.add(form.build());
  }

  for (final (called, renamed) in [('其他支出', false), ('雜項', true)]) {
    test('all of it counts under $called, in the reports, the budget and the '
        'widget alike', () {
      final l = book();
      l.budgetCommands
        ..setBudget('其他支出', 5000)
        ..setBudget(allSpending, 20000);
      if (renamed) rename(l, '其他支出', called);
      fileAll(l, called);

      // 75 + 600 + 100 + 15 + 300.
      expect(
        l.reportService.spendingBetween(day(2026, 12, 1), day(2026, 12, 31)),
        {called: 1090},
      );
      final budgets = LedgerBudgets(l).service;
      final budget = l.budgets.forCategory(called);
      expect(budget.limit, 5000);
      expect(budgets.spentAgainst(budget, 2026, 12), 1090);
      Object? figure() =>
          widgetSnapshot(widgetBookOf(l), WidgetFigures.amounts)!['figure'];
      expect(figure(), '1,090');
      // Left out of the whole budget, all of it is.
      l.categoryCommands.leaveOutOfBudget({called});
      expect(budgets.wholeSpending(2026, 12), 0);
      expect(figure(), '0');
      expect(ReviewList.of(l).loose, isEmpty);
    });
  }

  test('a cashback and an adjustment go under the renamed 其他收入', () {
    final l = book();
    rename(l, '其他收入', '外快');
    final form = ComposeForm(
      l,
      type: EntryType.income,
      draft: cardDraft(l, EntryType.income),
    )..setAmount(50);
    expect(form.category, '外快');
    l.entryCommands.add(
      Entry(
        id: 'found',
        date: day(2026, 12, 6),
        type: EntryType.income,
        amount: 40,
        account: 'cash',
        category: otherIncomeCategory,
        note: reconcileNote,
        mark: EntryMark.reconciliation,
      ),
    );
    final found = l.entries.byId('found')!;
    expect((found.category, found.isReconciliation), ('外快', true));
  });
}
