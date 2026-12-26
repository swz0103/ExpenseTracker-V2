import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/widgets/entry_words.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Batches implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  final day = DateTime.utc(2026, 10, 4);
  final lunch = Entry(
    id: 'lunch',
    date: day,
    type: EntryType.expense,
    amount: 1000,
    account: 'bank',
    category: '飲食',
    merchant: '好市多',
    note: '午餐',
  );
  final back = Entry(
    id: 'back',
    date: day,
    type: EntryType.income,
    amount: 300,
    account: 'bank',
    category: '飲食',
    refundOf: 'lunch',
  );

  Ledger book() => Ledger(
    today: day,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: [lunch, back],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Batches(),
  );

  test('D9: a refund reads 退款, income still reads 收入', () {
    expect(entrySpoken(back), '退款 300 元');
    final pay = Entry(
      id: 'pay',
      date: day,
      type: EntryType.income,
      amount: 300,
      account: 'bank',
      category: '薪資',
    );
    expect(entrySpoken(pay), '收入 300 元');
  });

  final buy = Entry(
    id: 'buy',
    date: day,
    type: EntryType.buy,
    amount: 105000,
    account: 'bank',
    category: '投資',
    holding: '2330',
    shares: 100,
    fee: 89,
  );
  final sell = Entry(
    id: 'sell',
    date: day,
    type: EntryType.sell,
    amount: 110000,
    account: 'bank',
    category: '投資',
    holding: '2330',
    shares: 100,
    fee: 156,
    tax: 330,
  );

  test('a trade reads what reached its account, as 買進 or 賣出, not as '
      'spending or income', () {
    expect(entryAmount(buy), '−105,089');
    expect(entrySpoken(buy), '買進 105,089 元');
    expect(entryAmount(sell), '+109,514');
    expect(entrySpoken(sell), '賣出 109,514 元');
    expect(entrySpoken(sell, hidden: true), '賣出 金額已隱藏');
    // The entry's own card shows the traded value, and reads that.
    expect(entrySpoken(buy, gross: true), '買進 105,000 元');
  });

  test('F06: shares are counted with thousands commas', () {
    final split = Entry(
      id: 'split',
      date: day,
      type: EntryType.dividend,
      amount: 0,
      account: 'bank',
      category: '股息',
      holding: '0050',
      shares: 21000,
      split: true,
    );
    final buy = Entry(
      id: 'buy',
      date: day,
      type: EntryType.buy,
      amount: 1000,
      account: 'bank',
      category: '投資',
      holding: '0050',
      shares: 1500,
    );
    final ledger = book();
    expect(entryAmount(split), '+21,000 股');
    expect(entryDetail(ledger, buy), '0050 · 1,500 股');
    // Two things a line on the screen; the account is read out.
    expect(entryDetailSpoken(ledger, buy), '0050 · 1,500 股 · 銀行');
  });

  test('a trade shows what reached or left the account', () {
    Entry trade(EntryType type, int amount, {int fee = 0, int tax = 0}) =>
        Entry(
          id: type.name,
          date: day,
          type: type,
          amount: amount,
          account: 'bank',
          holding: '2330',
          shares: type == EntryType.dividend ? 0 : 1000,
          fee: fee,
          tax: tax,
        );
    // A sale of 100,000 less 85 fee and 300 tax: 99,615 came in.
    expect(
      entryAmount(trade(EntryType.sell, 100000, fee: 85, tax: 300)),
      '+99,615',
    );
    // A dividend of 25,000 less the 528 premium: 24,472 came in.
    expect(entryAmount(trade(EntryType.dividend, 25000, tax: 528)), '+24,472');
    // A buy of 100,000 with an 85 fee: 100,085 left.
    expect(entryAmount(trade(EntryType.buy, 100000, fee: 85)), '−100,085');
    // A capital reduction returns its 40,000 whole.
    final reduction = Entry(
      id: 'r',
      date: day,
      type: EntryType.dividend,
      amount: 40000,
      account: 'bank',
      holding: '2330',
      shares: -500,
    );
    expect(entryAmount(reduction), '+40,000');
  });

  test('a holding without a name is shown by its code once', () {
    const named = Holding(
      '2330',
      '台積電',
      shares: 1,
      price: 1,
      cost: 1,
      change: 0,
    );
    const unnamed = Holding(
      '2330',
      '2330',
      shares: 1,
      price: 1,
      cost: 1,
      change: 0,
    );
    expect(holdingLabel(named), '2330 台積電');
    expect(holdingLabel(unnamed), '2330');
  });

  Entry shares(int count, {bool split = false, int cash = 0}) => Entry(
    id: 'shares',
    date: day,
    type: EntryType.dividend,
    amount: cash,
    account: 'bank',
    category: '股息收入',
    holding: '0050',
    shares: count,
    split: split,
  );

  test('a split, a 配股 or a 減資 without cash says its shares, not 0 元 '
      '(A56, F62)', () {
    final ledger = book();
    final split = shares(3000, split: true);
    expect(entryAmount(split), '+3,000 股');
    expect(entrySpoken(split), '分割 3,000 股');
    expect(entrySpoken(split, hidden: true), '分割 金額已隱藏');
    expect(entryDetail(ledger, split), '0050 · 分割');
    expect(entryTone(split), AppColors.muted);
    expect(entrySpoken(shares(50)), '配股 50 股');
    expect(entryAmount(shares(-400)), '−400 股');
    expect(entrySpoken(shares(-400)), '減資 400 股');

    // With cash it is read as the cash, and the shares stand beside.
    final both = shares(50, cash: 1200);
    expect(entryAmount(both), '+1,200');
    expect(entrySpoken(both), '股息 1,200 元');
    expect(entryDetail(ledger, both), '0050 · 配股 50 股');
  });

  test('a reconciliation is read as how the balance moved, neither 收入 nor '
      '支出 (A56, F71)', () {
    Entry of(EntryType type) => Entry(
      id: 'put-right',
      date: day,
      type: type,
      amount: 121,
      account: 'bank',
      category: '其他',
      mark: EntryMark.reconciliation,
    );
    expect(entrySpoken(of(EntryType.income)), '正 121 元');
    expect(entrySpoken(of(EntryType.expense)), '負 121 元');
    expect(entrySpoken(of(EntryType.income), hidden: true), '金額已隱藏');
    expect(entryTone(of(EntryType.income)), AppColors.muted);
  });

  test('a row says its first tag and how many more; 發票 is not one to say '
      '(A56, F54)', () {
    final ledger = book();
    Entry tagged(List<String> tags) => Entry(
      id: 'tagged',
      date: day,
      type: EntryType.expense,
      amount: 100,
      account: 'bank',
      category: '飲食',
      merchant: '好市多',
      tags: tags,
    );
    expect(entryDetail(ledger, tagged([])), '飲食 · 銀行');
    // Two things a line; the rest is read out.
    expect(entryDetail(ledger, tagged(['東京'])), '銀行 · #東京');
    expect(entryDetailSpoken(ledger, tagged(['東京'])), '飲食 · 銀行 · #東京');
    expect(
      entryDetail(ledger, tagged([Words.invoice, '東京', '家人'])),
      '銀行 · #東京 +1',
    );
    expect(entryDetail(ledger, tagged(['東京']), on: 'bank'), '飲食 · #東京');
    expect(entryDetail(ledger, tagged([Words.invoice])), '飲食 · 銀行');
  });
}
