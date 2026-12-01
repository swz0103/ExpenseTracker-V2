import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:domain/data_exchange.dart' show DayProblem, InvoiceRefusal;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/calc/import_file.dart';
import 'package:ledger_import_export/model/words.dart';

import '../support/fake_book.dart';

Entry _entry(String id, {String account = 'cash', String? group}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, 3),
  type: EntryType.expense,
  amount: 100,
  account: account,
  category: '飲食日常',
  merchant: '甲店',
  group: group,
);

void main() {
  test('each column read wrong says which, line by line', () {
    final book = FakeBook(
      entries: [_entry('d1', account: 'usd', group: 'taken')],
      trashed: {'binned'},
      rates: {'USD': (32.0, FoundOn.today)},
    );
    final found = importCsv(
      book,
      '日期,類型,金額,帳戶,分類,當沖,標記,退款對象,群組,台幣金額\n'
      '2026-10-03,支出,USD 5,現金,,,,,,\n'
      '2026-10-03,買進,100,證券,,也許,,,,\n'
      '2026-10-03,支出,100,現金,,,亂寫,,,\n'
      '2026-10-03,退款,100,現金,,,,d1,,\n'
      '2026-10-03,支出,0,現金,,,,,,\n'
      '2026-10-03,支出,100,現金,,,,,taken,\n'
      '2026-10-03,支出,100,現金,,,,,binned,\n'
      '2026-10-03,支出,100,現金,,,,,binned,\n'
      '2026-10-03,退款,1,美元,,,,d1,,0\n'
      '2026-10-03,退款,1,美元,,,,d1,,-3\n'
      '2026-10-03,,5,現金,,,,,,\n'
      '2026-10-03,,-5,現金,,,,,,\n',
      fallback: 'cash',
    );
    expect(found.problems, [
      ImportLineWords.skipped(
        2,
        importCurrencyWords('現金', kept: homeCode, read: 'USD'),
      ),
      ImportLineWords.skipped(3, importDayTradeWords),
      ImportLineWords.skipped(4, importMarkWords('亂寫')),
      ImportLineWords.skipped(
        5,
        importRefundTargetWords('d1', 'issue:RefundOtherCurrency'),
      ),
      ImportLineWords.skipped(6, importAmountWords),
      ImportLineWords.skipped(10, refundHomeWords(null)),
      ImportLineWords.skipped(11, refundHomeWords(null)),
    ]);
    final groups = {for (final e in found.entries) e.group};
    expect(groups, containsAll(<String?>['n4', 'n6']));
    expect(groups.contains('taken'), isFalse);
    expect(found.entries.last.type, EntryType.expense);
  });

  test('a refund into another account, one the book refuses, one dated too '
      'late, and one worth more at home than is left are left out', () {
    final original = Entry(
      id: 'o1',
      date: DateTime.utc(2026, 10, 1),
      type: EntryType.expense,
      amount: 100,
      account: 'usd',
      category: '飲食日常',
      home: 3000,
    );
    final found = importCsv(
      FakeBook(entries: [original], refused: {'壞店'}),
      '日期,類型,金額,帳戶,退款對象,商家,台幣金額,轉入帳戶,編號\n'
      '2026-10-03,退款,1,現金,o1,,,,\n'
      '2026-10-03,支出,1,現金,,壞店,,,\n'
      '2030-10-03,轉帳,1,現金,,,,國泰卡,t1\n'
      '2026-10-03,退款,1,美元,o1,,5000,,\n'
      '2026-10-03,退款,1,美元,o1,,1000,,\n',
      fallback: 'cash',
    );
    expect(found.problems, [
      ImportLineWords.skipped(
        2,
        importRefundTargetWords('o1', 'issue:RefundOtherCurrency'),
      ),
      ImportLineWords.skipped(3, 'issue:MissingAmount'),
      startsWith('第 4 行：日期晚於'),
      ImportLineWords.skipped(5, refundHomeWords(3000)),
    ]);
    expect(found.entries.single.home, 1000);
    expect(dayProblemWords(DayProblem.tooLate), contains('天後'));
    expect(invoiceRefusalWords(InvoiceRefusal.repeated), importAlreadyWords);
  });

  test('a split is spending under each category, its amounts read', () {
    final found = importCsv(
      FakeBook(),
      '日期,類型,金額,帳戶,分類\n'
      '2026-10-03,支出,100,現金,飲食日常=60;交通=40\n'
      '2026-10-03,支出,100,現金,飲食日常=x;交通=40\n',
      fallback: 'cash',
    );
    expect(found.entries.first.parts, hasLength(2));
    expect(found.categories.first.name, '交通');
  });

  test('an invoice the book would refuse is left out, naming its shop', () {
    final found = importInvoices(
      FakeBook(refused: {'甲店'}),
      'M|手機條碼|/ABC123|20261003|12345678|甲店|AB00000001|99|開立\n',
      account: 'card',
    );
    expect(found.entries, isEmpty);
    expect(found.problems.single, '甲店：issue:MissingAmount');
  });

  test('the words of a refund\'s worth at home and of a file too large', () {
    expect(refundHomeWords(null), contains('大於 0'));
    expect(refundHomeWords(0), contains('全部退完'));
    expect(refundHomeWords(1200), contains('1,200'));
    expect(importFileTooLargeWords(20 * 1024 * 1024), contains('20 MB'));
    expect(importSkippedTitle(3), '略過 3 行');
    expect(flipSpendingWords(signed: true), contains('帶正負號'));
    expect(
      importEstimatedWords(FoundOn.todayEarlierTooOld, oldBoard: '舊'),
      startsWith('舊；'),
    );
    expect(importEstimatedWords(FoundOn.today, oldBoard: '舊'), isNot('舊'));
  });
}
