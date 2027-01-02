import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model/category.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/invoices.dart';

Entry spent(
  DateTime day, {
  String note = '',
  String shop = '',
  int amount = 85,
  EntryMark? mark,
}) => Entry(
  id: 'e$amount$note',
  date: day,
  type: EntryType.expense,
  amount: amount,
  account: 'card',
  category: '飲食日常',
  note: note,
  merchant: shop,
  mark: mark,
);

/// The month reader of a book of [entries], as the app's inMonth reads.
MonthEntries monthOf(List<Entry> entries) =>
    (year, month) => [
      for (final e in entries)
        if (e.date.year == year && e.date.month == month) e,
    ];

/// A merchant's category and an invoice already kept, as an entry typed,
/// scanned or imported finds them.
void main() {
  test('a merchant takes the category used last, else the one its name '
      'hints at, else 其他支出; the categories are read only when needed', () {
    var read = 0;
    Iterable<Category> spending() {
      read++;
      return [Category('交通通勤', 'travel', 0), Category('飲食日常', 'food', 0)];
    }

    expect(guessCategory('居家生活', spending, '全聯', ''), '居家生活');
    expect(read, 0);
    expect(guessCategory(null, spending, '台塑石油 某某站', ''), '交通通勤');
    expect(guessCategory(null, spending, '某店', '咖啡'), '飲食日常');
    // One company's rides and meals are told apart.
    expect(guessCategory(null, spending, 'UBER *TRIP', ''), '交通通勤');
    expect(guessCategory(null, spending, 'UBER *EATS', ''), '飲食日常');
    // A hint to a category the book has not is passed over.
    expect(guessCategory(null, spending, '全聯', ''), feeCategory);
    expect(guessCategory(null, spending, '某間小店', '貼紙'), feeCategory);
  });

  test('a hint follows its starter category renamed, by its mark; a '
      'category by the starter name comes first', () {
    final renamed = [
      Category('吃飯', 'food', 0),
      Category('通勤', 'travel', 0),
      Category('其他交通', 'travel', 0),
    ];
    expect(guessCategory(null, () => renamed, '某店', '咖啡'), '吃飯');
    expect(guessCategory(null, () => renamed, '台塑石油', ''), '通勤');
    final both = [Category('外食', 'food', 0), Category('飲食日常', 'bag', 0)];
    expect(guessCategory(null, () => both, '某店', '咖啡'), '飲食日常');
  });

  test('a merchant nothing tells of goes to the one standing for 其他支出', () {
    final renamed = Category('雜項', 'other', 0, standsFor: const ['其他支出']);
    final food = Category('飲食日常', 'food', 0);
    expect(guessCategory(null, () => [food, renamed], '某間小店', ''), '雜項');
    final both = [renamed, Category('其他支出', 'other', 0)];
    expect(guessCategory(null, () => both, '某間小店', ''), '其他支出');
  });

  test('an invoice is in the book once its number is in a note', () {
    final day = DateTime.utc(2026, 10, 3);
    expect(invoiceRecorded(monthOf([]), day, 'AB12345678'), isFalse);
    final book = monthOf([spent(day, note: '發票 AB12345678')]);
    expect(invoiceRecorded(book, day, 'AB12345678'), isTrue);
    // Another month is not looked at.
    expect(
      invoiceRecorded(book, DateTime.utc(2026, 9, 3), 'AB12345678'),
      isFalse,
    );
    expect(hasInvoice(book, null, 'AB12345678'), isFalse);
  });

  test('an invoice entry of the day, shop and amount whose note was edited '
      'holds the invoice; one still noting its own number is another', () {
    final day = DateTime.utc(2026, 10, 3);
    final edited = spent(day, shop: '全聯', mark: EntryMark.invoice);
    final other = spent(
      day,
      note: '發票 CD87654321',
      shop: '全聯',
      mark: EntryMark.invoice,
    );
    bool holds(Entry e, {int amount = 85, String shop = '全聯'}) =>
        hasInvoice(monthOf([e]), day, 'AB12345678', shop: shop, amount: amount);
    expect(holds(edited), isTrue);
    expect(holds(edited, amount: 86), isFalse);
    expect(holds(edited, shop: '家樂福'), isFalse);
    expect(holds(other), isFalse);
    expect(holds(spent(day, shop: '全聯')), isFalse);
  });

  test('an invoice number is found as a word of its own', () {
    expect(notesInvoice('鮮奶 發票 AB12', 'AB12'), isTrue);
    expect(notesInvoice('鮮奶 發票 AB12', 'AB1'), isFalse);
    expect(notesInvoice('發票 XAB1', 'AB1'), isFalse);
    expect(notesInvoice('AB1，已付', 'AB1'), isTrue);
    expect(notesInvoice('發票 AB1', ''), isFalse);
  });

  test('one pair writes and reads an invoice\'s note', () {
    final note = invoiceNote(['拿鐵', '可頌'], 'AB12345678');
    expect(note, '拿鐵 等 2 項 發票 AB12345678');
    expect(invoiceNumberIn(note), 'AB12345678');
    expect(invoiceNote(const [], 'AB12345678'), '發票 AB12345678');
    expect(
      invoiceNote(['拿鐵'], 'AB12345678', tail: ' · 尾'),
      '拿鐵 發票 AB12345678 · 尾',
    );
    expect(invoiceNumberIn('發票 AB12345678 · 賣方 1'), 'AB12345678');
    // On a line of its own, as a note typed over can have it.
    expect(invoiceNumberIn('午餐\n發票 AB12345678'), 'AB12345678');
    // A note that names none: edited, or never an invoice's.
    expect(invoiceNumberIn('午餐'), isNull);
    expect(invoiceNumberIn('電子發票'), isNull);
    expect(RegExp('^$invoiceNumberShape\$').hasMatch('AB12345678'), isTrue);
  });

  test('an invoice made out to a business is told by its note', () {
    final note = invoiceNote(['文具'], 'AB12345678', toBusiness: true);
    expect(note, '文具 發票 AB12345678 · 買方有統編');
    expect(namesBusiness(note), isTrue);
    expect(invoiceNumberIn(note), 'AB12345678');
    // The seller's own tax id says nothing of the buyer.
    expect(namesBusiness('文具 發票 AB12345678 · 統編 12345678'), isFalse);
  });
}
