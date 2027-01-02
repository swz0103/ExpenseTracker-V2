import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:domain/data_exchange.dart' show DayProblem, InvoiceRefusal;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart' show Category;
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/model/words.dart';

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
      '2026-10-03,退款,USD 1,美元,,,,d1,,0\n'
      '2026-10-03,退款,USD 1,美元,,,,d1,,-3\n'
      '2026-10-03,,5,現金,,,,,,\n'
      '2026-10-03,,-5,現金,,,,,,\n',
      fallback: 'cash',
      // Lines with no 類型: read as the person said their positive amounts
      // are income.
      reading: UntypedReading.income,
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
    // A group the book or its trash has is kept under a new one, the
    // same for every line that writes it.
    expect(
      groups.where((g) => g != null && g != 'taken' && g != 'binned'),
      hasLength(2),
    );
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
    expect(refundHomeWords(1200, hidden: true), isNot(contains('1,200')));
    expect(importFileTooLargeWords(20 * 1024 * 1024), contains('20 MB'));
    expect(importSkippedTitle(3), '略過 3 行');
    expect(importNegativeReadWords(SpendingSigns.signed), '算支出');
    expect(importNegativeReadWords(SpendingSigns.plain), '算退回');
    final other = importCurrencyWords('現金', kept: 'TWD', read: 'USD');
    expect(importBlamesAccount(other, '現金'), isTrue);
    expect(importBlamesAccount(other, '銀行'), isFalse);
    expect(
      importEstimatedWords(FoundOn.todayEarlierTooOld, oldBoard: '舊'),
      startsWith('舊；'),
    );
    expect(importEstimatedWords(FoundOn.today, oldBoard: '舊'), isNot('舊'));
  });

  test('a refund with no 退款對象 takes back the latest spending of its '
      'account up to its day with enough left, the same shop\'s first; of '
      'one day\'s, the first written, the book\'s before the file\'s; '
      'spending read after the first refund is found too', () {
    Entry spent(String id, int day, String shop, {String account = 'cash'}) =>
        Entry(
          id: id,
          date: DateTime.utc(2026, 10, day),
          type: EntryType.expense,
          amount: 100,
          account: account,
          category: '飲食日常',
          merchant: shop,
        );
    final book = FakeBook(
      entries: [
        spent('late', 9, '乙店'),
        spent('tie1', 5, '甲店'),
        spent('tie2', 5, '甲店'),
        spent('early', 2, '甲店'),
        spent('other', 8, '甲店', account: 'card'),
      ],
    );
    final found = importCsv(
      book,
      '日期,類型,金額,帳戶,商家,備註,分類\n'
      '2026-10-06,退款,10,現金,,a,\n'
      '2026-10-09,退款,10,現金,甲店,b,\n'
      '2026-10-09,退款,10,現金,丙店,c,\n'
      '2026-10-05,支出,100,現金,甲店,d,飲食日常\n'
      '2026-10-05,退款,95,現金,甲店,e,\n'
      '2026-10-05,退款,95,現金,甲店,f,\n'
      '2026-10-05,退款,95,現金,甲店,g,\n'
      '2026-10-01,退款,10,現金,甲店,h,\n'
      '2026-10-09,退款,500,現金,,i,\n',
      fallback: 'cash',
    );
    String? of(String note) =>
        found.entries.firstWhere((e) => e.note == note).refundOf;
    // The latest of any shop, then the same shop's though older, then
    // the latest when no spending is at that shop.
    expect(of('a'), 'tie1');
    expect(of('b'), 'tie1');
    expect(of('c'), 'late');
    // Of 5 October's, the book's first with enough left (tie1 has 80
    // after a and b), then the file's own, read after the first refund;
    // then an earlier day's.
    final d = found.entries.firstWhere((e) => e.note == 'd').id;
    expect([of('e'), of('f'), of('g')], ['tie2', d, 'early']);
    // None on or before its day, and none with that much left: a line
    // typed 退款 takes back a purchase or nothing, so it is left out and
    // says why (only spending written negative is read as income when no
    // purchase is found).
    expect(found.entries.where((e) => e.note == 'h' || e.note == 'i'), isEmpty);
    expect(found.entries, hasLength(7));
    expect(found.problems, [
      ImportLineWords.skipped(9, importNoOriginalWords),
      ImportLineWords.skipped(10, importNoOriginalWords),
    ]);
  });

  test('every transfer with a fee into a loan books it as the interest '
      'the book last booked for it', () {
    final book = FakeBook(
      categories: [
        Category('房貸利息', 'other', 1),
        Category(feeCategory, 'other', 1),
      ],
      entries: [
        Entry(
          id: 'paid',
          date: DateTime.utc(2026, 9, 1),
          type: EntryType.transfer,
          amount: 1000,
          account: 'cash',
          to: 'loan',
          fee: 10,
          feeAs: '房貸利息',
          category: '',
        ),
      ],
    );
    final found = importCsv(
      book,
      '日期,類型,金額,帳戶,轉入帳戶,手續費\n'
      '2026-10-01,轉帳,1000,現金,房貸,12\n'
      '2026-10-02,轉帳,1000,現金,房貸,0\n'
      '2026-10-03,轉帳,1000,現金,房貸,13\n',
      fallback: 'cash',
    );
    expect([for (final e in found.entries) e.feeAs], ['房貸利息', null, '房貸利息']);
  });

  test('the latest dated interest, not the latest '
      'written', () {
    Entry paid(String id, DateTime day, String feeAs) => Entry(
      id: id,
      date: day,
      type: EntryType.transfer,
      amount: 1000,
      account: 'cash',
      to: 'loan',
      fee: 10,
      feeAs: feeAs,
      category: '',
    );
    final book = FakeBook(
      categories: [
        Category('房貸利息', 'other', 1),
        Category('舊利息', 'other', 1),
        Category(feeCategory, 'other', 1),
      ],
      entries: [
        paid('late', DateTime.utc(2026, 9, 1), '房貸利息'),
        // Written after, dated before: a payment typed in late.
        paid('back', DateTime.utc(2026, 8, 1), '舊利息'),
      ],
    );
    final found = importCsv(
      book,
      '日期,類型,金額,帳戶,轉入帳戶,手續費\n'
      '2026-10-01,轉帳,1000,現金,房貸,12\n',
      fallback: 'cash',
    );
    expect(found.entries.single.feeAs, '房貸利息');
  });
}
