import 'package:design/display/amount.dart'
    show hiddenSpoken, priceMove, stockPrice;
import 'package:design/display/shown.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/search_messages.dart';
import 'package:expense_tracker/src/features/entries/forms/entry_view_card.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// 隱藏金額 hides every amount the book holds, on screen and to a screen
/// reader: every place a person reaches (places.dart's own lists, and on
/// the large book as well), and an entry looked at with each detail that
/// holds an amount, opened with amounts hidden, writes no run of three
/// digits or more (its commas and decimal point aside, so `31.50` is four)
/// in its words or in what a screen reader says, past what is no amount of
/// the book:
///
/// - a day, a month, a year or a time (`2026 / 10`, `2025/1/8`, `21:00`);
/// - a share or a count (`12.0%`, `117 天`, `37 次`);
/// - a stock's code (`2330`), and its price and the day's move on one
///   share (`1,050`, `▲ 4.00`, or `4.00` with amounts hidden): the
///   market's, not the book's;
/// - an invoice's number and the last four of a card's;
/// - what the person wrote in a name or a note;
/// - the forms where an amount is typed or changed ([_forms]), which show
///   the figure being changed, as 記一筆 does;
/// - the made-up figures of a sample, and the bank's rates ([_samples]).
///
/// A share stays, but not which way the book's own money moved: the
/// dots of 當日損益 are not red or green and the line under them says
/// 當日 0.8%, not 當日漲 or 當日跌 (market_section_test).
void main() {
  setUpAll(loadFonts);

  test('the finder tells an amount from words that hold no amount', () {
    // Amounts, however written: grouped, with cents, signed, in words.
    for (final words in [
      '1,234',
      '餐飲 980',
      'USD 31.50',
      '−USD 12.50',
      '早餐 4.50',
      '¥ 1,234.5',
    ]) {
      expect(writesAmount(words, const []), isTrue, reason: words);
    }
    // No amount: days, times, shares, counts, a move, what is excused,
    // and a short figure, which the books' amounts are chosen never to
    // be (each of them has three digits or more).
    for (final words in [
      '2026 / 10',
      '2026 年 10 月',
      '10 月  2026',
      '2025/1/8',
      '21:00',
      '12.0%',
      '−3.5%',
      '117 天',
      '37 次',
      '▲ 4.00',
      '3 期 · 首期 ••••',
      '紀錄 135',
      '找到 135 項',
      '45',
    ]) {
      expect(writesAmount(words, const []), isFalse, reason: words);
    }
    expect(writesAmount('台積電 2330', const ['2330']), isFalse);
  });

  test('each place excused here is a place still', () {
    final named = {for (final place in allPlaces) place.name};
    for (final name in {..._forms, ..._samples.keys}) {
      expect(
        named.contains(name) || _details.any((d) => name == _viewOf(d.$1)),
        isTrue,
        reason: name,
      );
    }
  });

  for (final place in _places) {
    testWidgets('${place.name}: with amounts hidden, no amount is shown or '
        'read out', (tester) async {
      final semantics = tester.ensureSemantics();
      await place.open(tester, const Look(360, 1, height: 2600, hidden: true));
      final shell = find.byType(AppShell, skipOffstage: false).evaluate();
      final book = shell.isEmpty
          ? null
          : (shell.single.widget as AppShell).ledger;
      // Opened by `showAs`, or nothing here says a thing.
      if (book != null) expect(book.amounts.hidden, isTrue);
      final market = <String>{
        // Those sold out too, and the day's move on one share of the rest:
        // the market's, as the price is.
        for (final h in book?.holdings.every ?? const <Holding>[]) ...[
          h.code,
          stockPrice(h.price),
        ],
        for (final h in book?.holdings.all ?? const <Holding>[])
          priceMove(h.move),
        // A stock a broker's mail names that the book may not hold.
        for (final c in book?.captures.all ?? const <Capture>[]) ?c.trade?.code,
      };
      // A name or note with figures in it is as the person wrote it.
      final written = <String>{
        for (final e in book?.entries.all ?? const <Entry>[])
          for (final words in [e.merchant, e.note])
            if (words.contains(RegExp(r'\d{3}'))) words,
      };
      final excused =
          {
              ...market,
              ...written,
              ...?_samples[place.name.replaceFirst(_large, '')],
            }.toList()
            // Longest first, so 1,050 goes before a code inside it.
            ..sort((a, b) => b.length - a.length);
      final faults = <String>{};
      void check(String what, String words) {
        if (words.isEmpty) return;
        // A screen shows the dots, never the words said for them: the day's
        // cards once drew 「支出 金…」.
        if (what == _shows && words.contains(hiddenSpoken)) {
          faults.add('$what 「${words.replaceAll('\n', ' ⏎ ')}」');
          return;
        }
        // A line read out that says one hidden figure in words says each
        // of them so, the dots never left beside: a line with two read the
        // gain in place of the shares (a holding's row before the cards, 2330
        // · 正 金額已隱藏 股 · 損益 ••••).
        if (what == _readsOut &&
            words
                .split('\n')
                .any(
                  (line) => line.contains(hiddenSpoken) && line.contains(_dots),
                )) {
          faults.add('$what 「${words.replaceAll('\n', ' ⏎ ')}」');
          return;
        }
        if (writesAmount(words, excused)) {
          faults.add('$what 「${words.replaceAll('\n', ' ⏎ ')}」');
        }
      }

      for (final text in find.byType(RichText).evaluate()) {
        check(
          _shows,
          (text.renderObject! as RenderParagraph).text.toPlainText(),
        );
      }
      // Every node a screen reader can reach: what it says, its value, its
      // tooltip and its hint.
      find.semantics
          .byPredicate((node) {
            final data = node.getSemanticsData();
            check(_readsOut, data.label);
            check(_readsOut, data.value);
            check(_readsOut, data.tooltip);
            check(_readsOut, data.hint);
            return false;
          })
          .evaluate()
          .toList();
      semantics.dispose();
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}

/// What a screen reader says, as against what a screen shows.
const _readsOut = 'reads out';

/// What a screen shows.
const _shows = 'shows';

/// A hidden figure as a screen shows it.
final _dots = const Shown(true).orDots('');

/// Every place there is, on its own book and on the large one, but the
/// forms: a place new to either list is checked with no more said here.
final _places = <Place>[
  for (final place in allPlaces)
    if (!_forms.contains(place.name)) place,
  for (final place in largePlaces)
    if (!_forms.contains(place.name)) Place('$_large${place.name}', place.open),
  for (final (name, entry, mode) in _details)
    Place(_viewOf(name), (tester, look) async {
      final ledger = look.on(demoLedger());
      await showScene(
        tester,
        look,
        Scaffold(
          body: SingleChildScrollView(
            child: EntryView(
              ledger: ledger,
              entry: entry,
              mode: mode,
              marks: const [],
              photos: null,
              receipt: null,
            ),
          ),
        ),
      );
    }),
];

/// Said before the name of a place of the large book.
const _large = 'large: ';

/// What looking at the entry of [_details] called [name] is called.
String _viewOf(String name) => 'entry view, $name';

/// The forms an amount is typed or changed on: they show the figure
/// being changed, as 記一筆 does with amounts hidden.
const _forms = {
  '預算 編輯',
  '總預算 編輯',
  '總預算 不算進去的分類',
  '編輯貸款',
  '編輯信用卡',
  '新增信用卡 有欠款',
  '編輯定期交易',
  '定期交易 重複',
  '定期交易 重複 每週',
  '定期交易 其他設定',
  'review: 編輯券商帳戶',
  'review: 編輯信用卡 本期應繳',
  '編輯目標',
  '過往投資 改一筆',
  '編輯紀錄',
};

/// The figures a place shows that are none of the book's: made up, as a
/// sample of what it does; anyone's to look up; or typed there by the
/// steps that lead to it, and what comes of them.
const _samples = <String, Set<String>>{
  // 本月概況's choices, each drawn with made-up figures.
  '桌面小工具': {'7,660'},
  // Two lines of a file to import, as an example.
  '匯入 CSV': {'268', '5,000'},
  // The two trades a fee is shown for, the same on every book.
  '券商手續費': {'100,000', '1,000'},
  // 每 100萬: a choice of how far apart milestones are, the same on every
  // book.
  '淨資產 改目標': {'100'},
  // The calculator's key.
  '記一筆 計算機': {'000'},
  // 100 shares at 900, and what they come to.
  '記一筆 賣出 填好': {'100', '900', '90,000', '270', '89,654'},
  // 900,000 shares at 900.
  '記一筆 買進 超過餘額': {
    ...{'900,000', '900', '810,000,000', '692,550', '810,692,550'},
  },
  // The spending read from a notice, in the form it is kept with.
  '編輯紀錄 從通知來的': {'268'},
  '通知匣 記一筆': {'268'},
  // The message itself, in the form its amount is written from.
  '通知匣 讀不懂的': {_unread},
  // The numbers drawn, and what each prize pays.
  '發票對獎 中獎號碼': {
    ...{'10,000,000', '2,000,000', '200,000'},
    ...{'89996565', '91098182', '54348835', '44991397', '06595111'},
  },
  '匯率': {..._rates, '1,000', '4,897'},
  '匯率 換成台幣': {..._rates, '1,000', '204.2'},
  '匯率 選國家': {..._rates, '1,000', '4,897'},
  '匯率 找國家': {..._rates, '1,000', '4,897'},
  '匯率 走勢': {'0.2106', '0.1968'},
  'entry view, a sale with fee and tax': {'2330'},
};

/// The notice of the preview's book that could not be read.
const _unread =
    '【刷卡通知】金額US\$12.99 卡號末四碼1234於 2026/10/02 22:10在NOTION LABS刷卡，'
    '點擊查看消費明細';

/// The bank's made-up rates of the preview.
const _rates = {
  ...{'32.05', '37.46', '0.02118', '42.87', '4.118'},
  ...{'0.9871', '21.17', '24.92', '4.531', '23.21'},
};

/// Whether [words] write an amount: a run of three digits or more, its
/// commas and decimal point aside (so 31.50 counts as one, of four), once
/// what is [excused] and what is no amount ([_notAmounts]) is taken out.
bool writesAmount(String words, List<String> excused) {
  var left = words;
  for (final known in excused) {
    left = left.replaceAll(known, '');
  }
  for (final notAmount in _notAmounts) {
    left = left.replaceAll(notAmount, '');
  }
  return RegExp(r'\d(?:[\d,.]*\d)?')
      .allMatches(left)
      .any((run) => run[0]!.replaceAll(RegExp('[,.]'), '').length >= 3);
}

/// Days, months, years, times, shares, counts and a price's move: words
/// with figures in them that are no amount of the book.
final _notAmounts = [
  RegExp(r'\d{4}\s*/\s*\d{1,2}(\s*/\s*\d{1,2})?'),
  RegExp(r'\d{4}\s*年'),
  // The month a page is on, its year small beside it: 10 月  2026.
  RegExp(r'\d{1,2} 月  \d{4}'),
  RegExp(r'^\d{4}$'),
  RegExp(r'\d{4}-\d{2}-\d{2}'),
  RegExp(r'\d{1,2}:\d{2}'),
  // An invoice's number, and the last of a card's.
  RegExp(r'[A-Z]{2}\d{8}'),
  RegExp(r'末四碼 \d{4}'),
  RegExp(r'[+\-−]?\d[\d,.]*\s*%'),
  RegExp(r'\d[\d,]*\s*(天|筆|次|個|項|期|月|日)'),
  RegExp(r'[▲▼]\s*[\d,.]+'),
  // A pill of 搜尋: a kind and how many of it were found.
  for (final kind in [
    SearchWords.all,
    SearchWords.records,
    SearchWords.merchants,
    SearchWords.recurring,
    SearchWords.settings,
  ])
    RegExp('^$kind \\d+\\+?\$'),
];

/// Entries looked at with every detail that holds an amount: its parts,
/// instalments, the worth in NT$, shares, fee and tax, and what a
/// transfer brought in. Each amount has three digits or more.
final _details = <(String, Entry, ComposeMode)>[
  (
    'split, in instalments, worth in NT\$',
    Entry(
      id: 'split',
      date: DateTime.utc(2026, 10, 1),
      type: EntryType.expense,
      amount: 9001,
      account: 'card',
      category: '飲食日常',
      parts: const [('早餐', 4321), ('午餐', 4680)],
      installments: 3,
      home: 287654,
    ),
    ComposeMode.expense,
  ),
  (
    'a sale with fee and tax',
    Entry(
      id: 'sale',
      date: DateTime.utc(2026, 10, 1),
      type: EntryType.sell,
      amount: 105000,
      account: 'bank',
      category: '',
      holding: '2330',
      shares: -1000,
      fee: 149,
      tax: 315,
    ),
    ComposeMode.investment,
  ),
  (
    'a transfer and what it brought in',
    Entry(
      id: 'moved',
      date: DateTime.utc(2026, 10, 1),
      type: EntryType.transfer,
      amount: 3150,
      account: 'bank',
      to: 'cash',
      received: 3149,
      home: 3150,
      category: '',
    ),
    ComposeMode.transfer,
  ),
];
