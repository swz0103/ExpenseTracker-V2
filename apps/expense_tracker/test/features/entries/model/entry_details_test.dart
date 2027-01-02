import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/model/entry_details.dart';
import 'package:design/display/shown.dart';
import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';

Ledger _book() => Ledger(
  today: DateTime.utc(2026, 10, 4),
  accounts: const [
    Account('bank', '銀行', AccountKind.bank, 0),
    Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
  ],
  categories: const [],
  entries: const [],
  holdings: const [],
  budgets: const [],
  recurring: const [],
);

Entry _entry({
  EntryType type = EntryType.expense,
  String to = '',
  int? received,
  int? home,
  String note = '',
  String merchant = '',
  List<String> tags = const [],
  int installments = 1,
}) => Entry(
  id: 'e',
  date: DateTime.utc(2026, 10, 4),
  type: type,
  amount: 1000,
  account: 'bank',
  to: to.isEmpty ? null : to,
  received: received,
  home: home,
  note: note,
  merchant: merchant,
  tags: tags,
  installments: installments,
  category: '餐飲',
);

void main() {
  test('money out is −, money in is +, a transfer has no sign', () {
    expect(entrySign(EntryType.expense), '−');
    expect(entrySign(EntryType.buy), '−');
    expect(entrySign(EntryType.income), '+');
    expect(entrySign(EntryType.dividend), '+');
    expect(entrySign(EntryType.transfer), '');
  });

  test('a transfer is called by both accounts', () {
    final l = _book();
    expect(
      entryTitle(l.accounts, _entry(type: EntryType.transfer, to: 'usd')),
      '銀行 → 美元',
    );
    // Otherwise its title: the note, or the category without one.
    expect(entryTitle(l.accounts, _entry()), '餐飲');
    expect(entryTitle(l.accounts, _entry(note: '午餐')), '午餐');
  });

  test('only what was written shows, in order', () {
    final l = _book();
    final plain = entryDetails(
      l.accounts,
      _entry(),
      '餐飲',
      today: l.today,
      shown: const Shown(false),
    );
    expect([for (final (k, _) in plain) k], ['帳戶', '日期']);
    final full = entryDetails(
      l.accounts,
      _entry(merchant: '便當店', tags: ['家用'], installments: 3, note: '同事'),
      // The note shows apart only where something else is the title.
      '銀行 → 美元',
      today: l.today,
      shown: const Shown(false),
      heardFrom: ['國泰世華通知', '帳單'],
    );
    expect(
      [for (final (k, _) in full) k],
      ['帳戶', '日期', '商家', '標籤', '分期', '來源', '備註'],
    );
    expect(full[5].$2, '國泰世華通知、帳單');
    expect(full[3].$2, '#家用');
  });

  test('a note that only repeats the title is left out', () {
    final l = _book();
    final details = entryDetails(
      l.accounts,
      _entry(note: '午餐'),
      '午餐',
      today: l.today,
      shown: const Shown(false),
    );
    expect(details.any((d) => d.$1 == '備註'), isFalse);
  });

  test('a transfer into another currency shows what arrived in it', () {
    final l = _book();
    final details = entryDetails(
      l.accounts,
      _entry(type: EntryType.transfer, to: 'usd', received: 3150, home: 1000),
      '銀行 → 美元',
      today: l.today,
      shown: const Shown(false),
    );
    expect(details.where((d) => d.$1 == '帳戶'), isEmpty);
    expect(details, contains(('轉入金額', 'USD 31.50')));
    expect(details, contains(('折合新台幣', '1,000')));
  });

  // With 隱藏金額 on, the tiles under the hidden amount hide theirs
  // too: the parts, the instalments, the shares, the fee and tax, the
  // worth in NT$ and what a transfer brought in.
  test('with amounts hidden, no tile writes an amount', () {
    final l = _book();
    final details = [
      ...entryDetails(
        l.accounts,
        Entry(
          id: 'e',
          date: DateTime.utc(2026, 10, 4),
          type: EntryType.expense,
          amount: 9001,
          account: 'usd',
          category: '餐飲',
          parts: const [('早餐', 4321), ('午餐', 4680)],
          installments: 3,
          fee: 125,
          tax: 316,
          home: 287654,
        ),
        '餐飲',
        today: l.today,
        shown: const Shown(true),
      ),
      ...entryDetails(
        l.accounts,
        _entry(type: EntryType.transfer, to: 'usd', received: 3150, home: 1000),
        '銀行 → 美元',
        today: l.today,
        shown: const Shown(true),
      ),
    ];
    expect([
      for (final (k, _) in details) k,
    ], containsAll(['拆分', '分期', '手續費', '稅', '折合新台幣', '轉入金額']));
    // Each tile as written, so a two-digit or a cents amount that slips
    // through shows as plainly as a large one.
    expect(
      [
        for (final detail in details)
          if (detail.$1 != '日期') detail,
      ],
      const [
        ('帳戶', '美元'),
        ('拆分', '早餐 ••••、午餐 ••••'),
        ('分期', '3 期 · 首期 ••••，其後每期 ••••'),
        ('手續費', '••••'),
        ('稅', '••••'),
        ('折合新台幣', '••••'),
        ('折合新台幣', '••••'),
        ('轉入金額', '••••'),
      ],
    );
  });

  test('account, day, merchant and tags go on the card, the note beside '
      'the receipt, the rest under them', () {
    final parts = entryParts([
      (Words.account, '銀行'),
      (Words.date, '10 月 4 日'),
      (Words.merchant, '八方雲集'),
      ('分期', '3 期'),
      (Words.tag, '#公司'),
      (Words.fee, '15'),
      (Words.note, '加一碗酸辣湯'),
    ]);
    expect(parts.chips, [
      (Words.account, '銀行'),
      (Words.date, '10 月 4 日'),
      (Words.merchant, '八方雲集'),
      (Words.tag, '#公司'),
    ]);
    expect(parts.note, '加一碗酸辣湯');
    expect(parts.cells, [('分期', '3 期'), (Words.fee, '15')]);
    expect(entryParts(const []).note, isNull);
  });

  test('a sale that was a day trade says so', () {
    final l = _book();
    List<(String, String)> of({required bool dayTrade}) => entryDetails(
      l.accounts,
      Entry(
        id: 's',
        date: l.today,
        type: EntryType.sell,
        amount: 100000,
        account: l.accounts.all.first.id,
        category: investmentCategory,
        holding: '2330',
        shares: 1000,
        tax: 150,
        dayTrade: dayTrade,
      ),
      '賣出',
      today: l.today,
      shown: const Shown(false),
    );
    expect(of(dayTrade: true), contains(('賣出方式', '當沖')));
    expect(of(dayTrade: false).map((d) => d.$1), isNot(contains('賣出方式')));
  });
}
