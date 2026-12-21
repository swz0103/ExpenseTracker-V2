import 'dart:io';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every service of the ledger keeps its answers in the one cache
/// (`Ledger._cache`), each under a key that starts with its name. Two
/// answers under the same key are one: whichever was asked first is
/// handed to both.
void main() {
  Ledger book() {
    final today = DateTime.utc(2026, 10, 4);
    return Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: [
        Entry(
          id: 'pay',
          date: today,
          type: EntryType.income,
          amount: 100,
          account: 'bank',
          category: '薪水',
          merchant: '公司',
        ),
        Entry(
          id: 'eat',
          date: today,
          type: EntryType.expense,
          amount: 50,
          account: 'bank',
          category: '飲食',
          merchant: '早餐店',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
  }

  test('記一筆 offers every merchant written, and 商家 lists only those '
      'spent at, whichever is asked first', () {
    // Both were kept under ('merchants', today): the 商家 tab, opened
    // after 記一筆, listed an income's 公司 with 0 visits (R97-2), and
    // 記一筆, opened after it, lost 公司.
    final pickerFirst = book();
    expect(pickerFirst.entryQueryService.merchants, ['公司', '早餐店']);
    expect(pickerFirst.reportService.merchants, ['早餐店']);
    final tabFirst = book();
    expect(tabFirst.reportService.merchants, ['早餐店']);
    expect(tabFirst.entryQueryService.merchants, ['公司', '早餐店']);
  });

  test('no two answers kept by the ledger are named alike', () {
    // The name each answer is kept under: the first word of its key.
    final named = RegExp(r"remember(?:<[^>]*>)?\(\s*\(?\s*'([^']+)'");
    final where = <String, List<String>>{};
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      for (final m in named.allMatches(f.readAsStringSync())) {
        (where[m.group(1)!] ??= []).add(f.path);
      }
    }
    expect(where, isNotEmpty);
    expect({
      for (final MapEntry(:key, :value) in where.entries)
        if (value.length > 1) key: value,
    }, isEmpty);
  });
}
