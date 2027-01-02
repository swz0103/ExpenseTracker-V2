import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/feature/capture_row.dart';
import 'package:ledger_captures/src/feature/trade_group_card.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/screen.dart';

void main() {
  final done = <String>[];

  Future<void> show(
    WidgetTester tester,
    FakeBook book, {
    bool hidden = false,
    TextScaler? words,
  }) async {
    done.clear();
    final card = SingleChildScrollView(
      child: TradeGroupCard(
        scope: scopeOf(book, frame: FakeFrame(book)..amountsHidden = hidden),
        drafts: tradesIn(book, codeOf: book.trades.codeOf),
        onTick: (d) => done.add('tick ${d.capture.id}'),
        onOpen: (d) => done.add('open ${d.capture.id}'),
        onPickAccount: () => done.add('account'),
        onSkip: (d) => done.add('skip ${d.capture.id}'),
      ),
    );
    await onScreen(
      tester,
      words == null
          ? card
          : MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 1200),
                textScaler: words,
              ),
              child: card,
            ),
    );
  }

  /// What is told of a trade under its name.
  Finder line(String words) => find.text(words, findRichText: true);

  testWidgets('a trade is told as its statement has it, and what it comes to '
      'with the fee and the tax', (tester) async {
    await show(
      tester,
      FakeBook(
        [
          tradedOf('m.0'),
          tradedOf(
            'm.1',
            sell: true,
            shares: 30,
            price: 40.1,
            amount: 1203,
            fee: 1,
            tax: 3,
          ),
        ],
        [tradeWritten('held', day: 1)],
      ),
    );
    expect(find.text('股票交易'), findsOneWidget);
    expect(find.text('交割戶'), findsOneWidget);
    expect(find.text('買進 台灣範例'), findsOneWidget);
    for (final said in [
      '1,000 股 · 50.05',
      '手續費 20',
      '30 股 · 40.1',
      '手續費 1 · 交易稅 3',
    ]) {
      expect(line(said), findsOneWidget, reason: said);
    }
    expect(line('12/18 · 9901'), findsNWidgets(2));
    expect(line('交割 12/22'), findsNWidgets(2));
    expect(find.text('50,070'), findsOneWidget);
    expect(find.text('賣出 台灣範例'), findsOneWidget);
    // Neither is spending: no sign, and not its colour.
    final paid = tester.widget<Text>(find.text('1,199'));
    expect(paid.style?.color, AppColors.ink);
    await tester.tap(tickOf('m.0'));
    await tester.tap(find.text('賣出 台灣範例'));
    await tester.tap(find.text('交割戶'));
    expect(done, ['tick m.0', 'open m.1', 'account']);
  });

  testWidgets('what is to be looked at first is said, and read out', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final (book, doubt) in [
      (FakeBook([tradedOf('m.0', unverified: true)]), '未驗證'),
      (FakeBook([tradedOf('m.0')], [tradeWritten('w')]), '帳本裡已經有了'),
      (
        FakeBook([
          tradedOf('m.0', state: CaptureState.ignored),
          tradedOf('n.0'),
        ]),
        '和另一封信同一筆',
      ),
      (FakeBook([tradedOf('m.0', sell: true)]), '帳本裡的股數不夠，先補過往投資'),
      (FakeBook([tradedOf('m.0', agrees: false)]), '金額對不起來'),
      (FakeBook([tradedOf('m.0', name: '沒聽過')]), '點這裡選是哪一檔'),
    ]) {
      await show(tester, book);
      expect(find.textContaining(doubt, findRichText: true), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('50,0[37]0 元.*$doubt')),
        findsOneWidget,
        reason: doubt,
      );
      await tester.pumpWidget(const SizedBox());
    }
    handle.dispose();
  });

  testWidgets('one that cannot be ticked can be left out by itself', (
    tester,
  ) async {
    await show(
      tester,
      FakeBook([tradedOf('m.0', sell: true), tradedOf('m.1', shares: 5)]),
    );
    expect(tickOf('m.0'), findsNothing);
    expect(tickOf('m.1'), findsOneWidget);
    await tester.tap(find.text('略過'));
    expect(done, ['skip m.0']);
  });

  testWidgets('before an account is known, the head asks for one', (
    tester,
  ) async {
    final book = FakeBook([tradedOf('m.0')]);
    book.trades.lastAccount = null;
    await show(tester, book);
    expect(tickOf('m.0'), findsNothing);
    await tester.tap(find.text('選帳戶'));
    expect(done, ['account']);
  });

  testWidgets('no figure is shown or read out while amounts are hidden', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(tester, FakeBook([tradedOf('m.0')]), hidden: true);
    expect(line('•••• 股 · ••••'), findsOneWidget);
    for (final figure in ['50,070', '1,000', '50.05', '20 ']) {
      expect(find.textContaining(figure, findRichText: true), findsNothing);
      expect(find.bySemanticsLabel(RegExp(figure)), findsNothing);
    }
    expect(
      find.bySemanticsLabel('買進 台灣範例，金額已隱藏，12/18，9901，交割 12/22'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('large words have the amount under the rest, in full', (
    tester,
  ) async {
    await show(
      tester,
      FakeBook([tradedOf('m.0', name: '一檔名字很長的示範高股息基金', code: '9901')]),
      words: const TextScaler.linear(2),
    );
    expect(tester.takeException(), isNull);
    final row = find.byType(CaptureRow);
    final amount = tester.getTopLeft(find.text('50,070'));
    final facts = tester.getBottomLeft(
      find.descendant(of: row, matching: line('交割 12/22')),
    );
    expect(amount.dy, greaterThanOrEqualTo(facts.dy));
  });
}
