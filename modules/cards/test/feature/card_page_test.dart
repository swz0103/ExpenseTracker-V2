import 'package:design/keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_cards/src/feature/card_page.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import '../support/fake_cards.dart';

Future<FakeFrame> _show(
  WidgetTester tester,
  FakeCards cards, {
  bool edited = false,
}) async {
  tester.view.physicalSize = const Size(420, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final frame = FakeFrame(cards);
  await tester.pumpWidget(
    onScreen(
      CardPage(
        page: PageContext(book: frame, edits: frame, nav: frame, id: 'card'),
        book: cards,
        looks: looks(cards.asked, edited: edited),
        accountId: 'card',
      ),
    ),
  );
  await tester.pumpAndSettle();
  return frame;
}

final _tv = spend('tv', DateTime.utc(2026, 8, 1), 3000, installments: 3);

FakeCards _cards({int owed = 1200, bool refuse = false, Account? card}) =>
    FakeCards(
      card: card,
      owed: owed,
      debt: 3000,
      plans: [_tv],
      refuse: refuse,
      entries: [
        spend('a', DateTime.utc(2026, 10, 21), 500),
        spend('b', DateTime.utc(2026, 10, 22), 200),
      ],
    );

void main() {
  testWidgets('the statement, what is spent since, the credit left, the '
      'instalments and the settings, in the words the page always said', (
    tester,
  ) async {
    await _show(tester, _cards());
    for (final text in [
      '日常卡',
      '本期應繳 · 9/21–10/20',
      '1,200',
      '繳卡款',
      '記一筆',
      '對帳',
      '未出帳',
      // 700 spent since and the 1,000 of this cycle's instalment.
      '1,700',
      '分期這一期',
      '可用額度',
      '46,000',
      '已用 8%',
      '下次結帳',
      '11/20',
      // On the line of the card's days: 結帳, 今天, 繳款 and the next.
      '結帳',
      '10/20',
      '今天',
      '10/25',
      '繳款',
      '11/5',
      '今年回饋',
      '今年年費',
      '分期中',
      '下期 1,000',
      '第 2 / 3 期 · 剩 1,000',
      '10/21 起',
      '設定',
      '結帳日',
      '每月 20 日',
      '繳款日',
      '每月 5 日',
      '信用額度',
      '50,000',
    ]) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    expect(find.text('還沒有新的刷卡'), findsNothing);
    // One plan says what is left of it itself; no fee was charged.
    expect(find.textContaining('還沒入帳'), findsNothing);
    expect(find.textContaining('年費 '), findsNothing);
  });

  testWidgets('what was owed when the card was added and is not billed yet '
      'is said among what is spent since', (tester) async {
    await _show(
      tester,
      FakeCards(
        card: Account(
          'card',
          '日常卡',
          AccountKind.card,
          -5000,
          unbilledOpening: (owed: 5000, on: DateTime.utc(2026, 10, 22)),
        ),
      ),
    );
    expect(find.text('加入時的欠款'), findsOneWidget);
    // On its own line, and the sum over it.
    expect(find.text('5,000'), findsNWidgets(2));
    expect(find.text('還沒有新的刷卡'), findsNothing);
  });

  testWidgets('what is not billed yet stands under the day it was spent, the '
      "marks of a day's on a line of their own", (tester) async {
    final cards = FakeCards(
      entries: [
        spend('a', DateTime.utc(2026, 10, 21), 500),
        spend('b', DateTime.utc(2026, 10, 22), 200),
        spend('c', DateTime.utc(2026, 10, 22), 100),
      ],
    );
    await _show(tester, cards);
    final down = [
      for (final text in ['未出帳', '10月22日', 'c', 'b', '10月21日', 'a'])
        tester.getTopLeft(find.text(text).last).dy,
    ];
    expect(down, [...down]..sort());
    expect(find.text('10月22日'), findsOneWidget);
    for (final row in [
      ('c', above: false, below: true),
      ('b', above: true, below: false),
      ('a', above: false, below: false),
    ]) {
      expect(find.byKey(ValueKey(row)), findsOneWidget, reason: '$row');
    }
  });

  testWidgets('its buttons open the composer, 對帳, the entries and the form', (
    tester,
  ) async {
    final cards = _cards();
    await _show(tester, cards);
    await tester.tap(find.text('繳卡款'));
    expect(cards.drafted?.amount, 1200);
    await tester.tap(find.text('記一筆'));
    expect(cards.drafted?.type, EntryType.expense);
    await tester.tap(find.text('對帳'));
    await tester.tap(find.text('a'));
    await tester.tap(find.text('今年回饋'));
    expect(cards.drafted?.mark, EntryMark.reward);
    await tester.tap(find.text('今年年費'));
    expect(cards.drafted?.mark, EntryMark.annualFee);
    await tester.tap(find.text('編輯'));
    await tester.pumpAndSettle();
    expect(cards.asked, [
      'compose transfer',
      'compose expense',
      'reconcile card',
      'show a',
      'compose income',
      'compose expense',
      'edit card',
    ]);
  });

  testWidgets('deleted or archived from its form: back to the accounts', (
    tester,
  ) async {
    final cards = _cards();
    await _show(tester, cards, edited: true);
    await tester.tap(find.text('編輯'));
    await tester.pumpAndSettle();
    expect(cards.asked, ['edit card', 'back']);
  });

  testWidgets('the next close is moved by the day picked; a refusal is told', (
    tester,
  ) async {
    for (final refuse in [false, true]) {
      final cards = _cards(refuse: refuse);
      await _show(tester, cards);
      await tester.tap(find.byKey(Keys.moveClose));
      await tester.pumpAndSettle();
      expect(cards.asked, [
        'pick 這期改在哪天結帳 14-27 [21]',
        refuse ? 'refused' : 'move card 20 18',
      ]);
    }
  });

  testWidgets('a close the book cannot move offers only the day it is on', (
    tester,
  ) async {
    final cards = _cards()..range = null;
    await _show(tester, cards);
    await tester.tap(find.byKey(Keys.moveClose));
    await tester.pumpAndSettle();
    expect(cards.asked.first, 'pick 這期改在哪天結帳 20-20 [21]');
  });

  testWidgets('no day before today is offered', (tester) async {
    for (final (range, said) in [
      ((DateTime.utc(2026, 10, 20), DateTime.utc(2026, 10, 30)), '25-30'),
      ((DateTime.utc(2026, 10, 10), DateTime.utc(2026, 10, 20)), '20-20'),
    ]) {
      final cards = _cards()..range = range;
      await _show(tester, cards);
      await tester.tap(find.byKey(Keys.moveClose));
      await tester.pumpAndSettle();
      expect(cards.asked.first, 'pick 這期改在哪天結帳 $said [21]');
    }
  });

  testWidgets('paid, with no limit, no plans and nothing since, on a card in '
      'another currency', (tester) async {
    await _show(
      tester,
      FakeCards(
        card: const Account(
          'card',
          '旅行卡',
          AccountKind.card,
          0,
          currency: 'USD',
        ),
      ),
    );
    // The statement under way leads, the one paid beside the figures.
    expect(find.text('未出帳 · 10/21–11/20'), findsOneWidget);
    expect(find.text('11/20 結帳 · 還有 26 天'), findsOneWidget);
    expect(find.text('上期帳單'), findsOneWidget);
    expect(find.text('已繳清'), findsOneWidget);
    expect(find.text('9/21–10/20'), findsOneWidget);
    expect(find.textContaining('應繳'), findsNothing);
    expect(find.text('繳卡款'), findsNothing);
    expect(find.text('對帳'), findsNothing);
    expect(find.text('未設定額度'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('未設定'), findsOneWidget);
    expect(find.text('分期中'), findsNothing);
    expect(find.text('還沒有新的刷卡'), findsOneWidget);
  });

  testWidgets('hidden amounts are dots', (tester) async {
    final cards = FakeCards(hidden: true, debt: 100);
    await _show(tester, cards);
    expect(find.text('••••'), findsWidgets);
    expect(find.text('50,000'), findsNothing);
  });

  testWidgets('a card gone by another way goes back', (tester) async {
    final cards = _cards()..gone = true;
    await _show(tester, cards);
    expect(cards.asked, ['back']);
    expect(find.text('日常卡'), findsNothing);
  });
}
