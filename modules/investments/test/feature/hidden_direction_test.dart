import 'package:design/design_system.dart' show Pill, solidFill;
import 'package:design/theme.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_page.dart';
import 'package:ledger_investments/src/feature/investments.dart';
import 'package:ledger_investments/src/feature/investments_page_book.dart';

import '../support/fake_investments.dart';

/// With 隱藏金額 on, the book's own direction is hidden
/// on 投資 and a holding's page as on 總覽 (docs/product.md): a book
/// that gained and one that lost, their stocks moving alike, look and read
/// the same but for the sizes of their percents. The stocks' own moves
/// are the market's and are shown as ever.
void main() {
  /// A book that gained ([up]) or lost on 台積電 and on 鴻海, sold out;
  /// the stocks themselves moved alike in both, by [day] today.
  FakeInvestments book({
    required bool up,
    required bool hidden,
    int day = 3000,
  }) {
    final cost = up ? 500000 : 700000;
    return FakeInvestments(
      holdings: [
        Holding(
          '2330',
          '台積電',
          shares: 1000,
          price: 600,
          cost: cost,
          change: day,
          realized: up ? 2000 : -2000,
        ),
        Holding(
          '2317',
          '鴻海',
          shares: 0,
          price: 100,
          cost: 0,
          change: 0,
          realized: up ? 3000 : -3000,
        ),
      ],
      entries: [
        trade(
          'b',
          EntryType.buy,
          DateTime.utc(2025, 10, 1),
          cost,
          shares: 1000,
        ),
      ],
      quoted: {'2330'},
      quotedOn: DateTime.utc(2026, 10, 8),
      hidden: hidden,
    );
  }

  /// [page] of [of], on a tall screen.
  Future<void> open(WidgetTester tester, FakeInvestments of, {String? page}) {
    final frame = FakeFrame(of);
    final pages = InvestmentsPageBook(of, frame);
    return onScreen(
      tester,
      page == null
          ? InvestmentsPage(book: pages, nav: frame, onFees: () {})
          : HoldingPage(
              book: pages,
              nav: frame,
              code: page,
              looks: fakeLooks(),
            ),
      height: 6000,
    );
  }

  /// Every number as `#`, so two sizes of a percent read alike.
  String bare(String text) => text.replaceAll(RegExp(r'\d+'), '#');

  /// What the screen under [within] shows and says: each piece of text
  /// with its colour, each fill, and each line a screen reader says.
  List<String> screen(WidgetTester tester, {Finder? within}) {
    final root = within ?? find.byType(Scaffold);
    final shown = <String>[];
    for (final r in tester.renderObjectList(
      find.descendant(of: root, matching: find.byType(RichText)),
    )) {
      (r as RenderParagraph).text.visitChildren((span) {
        if (span is TextSpan) {
          shown.add('${bare(span.text ?? '')} ${span.style?.color}');
        }
        return true;
      });
    }
    for (final r in tester.renderObjectList(
      find.descendant(of: root, matching: find.byType(DecoratedBox)),
    )) {
      if ((r as RenderDecoratedBox).decoration case BoxDecoration(
        :final color?,
      )) {
        shown.add('fill $color');
      }
    }
    void said(SemanticsNode node) {
      shown.add('said ${bare(node.label)} ${bare(node.value)}');
      node.visitChildren((child) {
        said(child);
        return true;
      });
    }

    said(tester.getSemantics(root));
    return shown;
  }

  for (final page in [null, '2330', '2317']) {
    final name = page ?? '投資';
    testWidgets('$name, amounts hidden: a gain and a loss look and read the '
        'same', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, book(up: true, hidden: true), page: page);
      final gained = screen(tester);
      await open(tester, book(up: false, hidden: true), page: page);
      final lost = screen(tester);
      // Signs and arrows left are the stock's own move, alike in both.
      expect(lost, gained);
      for (final word in ['賺了', '賠了']) {
        expect(gained.where((s) => s.contains(word)), isEmpty, reason: word);
      }
      // No words in red or green: the stock's own move is on its fill.
      for (final colour in [AppColors.rise, AppColors.fall]) {
        expect(
          gained.where((s) => !s.startsWith('fill') && s.contains('$colour')),
          isEmpty,
        );
      }
      semantics.dispose();
    });

    testWidgets('$name, amounts shown: a gain and a loss tell themselves', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester, book(up: true, hidden: false), page: page);
      final gained = screen(tester);
      await open(tester, book(up: false, hidden: false), page: page);
      expect(screen(tester), isNot(gained));
      semantics.dispose();
    });
  }

  // 總覽 hid each holding's way while 投資 and a
  // holding's page showed it in red or green with its sign, and with one
  // holding that is the book's own. Hidden, a stock that rose today and
  // one that fell look and read the same on both pages too.
  for (final page in [null, '2330']) {
    final name = page ?? '投資';
    testWidgets('$name, amounts hidden: a holding up today and one down look '
        'and read the same', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, book(up: true, hidden: true), page: page);
      final rose = screen(tester);
      await open(tester, book(up: true, hidden: true, day: -3000), page: page);
      expect(screen(tester), rose);
      for (final mark in ['▲', '▼', '+#', '−#', '-#']) {
        expect(
          rose.where((s) => !s.startsWith('said') && s.contains(mark)),
          isEmpty,
          reason: mark,
        );
      }
      for (final colour in [AppColors.rise, AppColors.fall]) {
        expect(rose.where((s) => s.contains('$colour')), isEmpty);
        expect(rose.where((s) => s.contains('${solidFill(colour)}')), isEmpty);
      }
      semantics.dispose();
    });
  }

  // 已實現 on a sold-out page was read with its sign as
  // written, and dots as dots; on the dividends card, 正 for a gain.
  for (final (page, at) in [('2317', '已賣光'), ('2330', '股息')]) {
    testWidgets('$at: 已實現 is read 賺 or 賠, 金額已隱藏 while hidden', (tester) async {
      final semantics = tester.ensureSemantics();
      List<String> said() => [
        for (final node
            in find.semantics
                .byPredicate((n) => n.label.contains('已實現 '))
                .evaluate())
          node.label,
      ];
      await open(tester, book(up: true, hidden: false), page: page);
      expect(said(), [contains('已實現 賺 ')]);
      await open(tester, book(up: false, hidden: false), page: page);
      expect(said(), [contains('已實現 賠 ')]);
      await open(tester, book(up: true, hidden: true), page: page);
      expect(said(), [contains('已實現 金額已隱藏')]);
      expect(said().join(), isNot(contains('•')));
      semantics.dispose();
    });
  }

  testWidgets("hidden, today's move of the book on 投資 says neither "
      'way: no colour, no sign', (tester) async {
    final semantics = tester.ensureSemantics();
    final days = <List<String>>[];
    for (final day in [3000, -3000]) {
      await open(tester, book(up: true, hidden: true, day: day));
      days.add(screen(tester, within: find.byType(Pill)));
    }
    expect(days.last, days.first);
    expect(days.first.join(), isNot(contains('+')));
    expect(days.first.join(), isNot(contains('-')));
    expect(days.first.join(), contains('${AppColors.ink}'));
    semantics.dispose();
  });

  testWidgets("shown, today's move keeps its colour and sign", (tester) async {
    await open(tester, book(up: true, hidden: false, day: -3000));
    final pill = tester.widget<Pill>(find.byType(Pill));
    expect(pill.color, AppColors.fall);
    expect(pill.text, contains('−0.5%'));
  });

  testWidgets("a holding gaining, shown: its gain's arrow and sign; hidden: "
      'its size alone', (tester) async {
    await open(tester, book(up: true, hidden: false), page: '2330');
    expect(find.text('+100,000'), findsOneWidget);
    expect(find.text('▲\u00A020.0%'), findsOneWidget);
    await open(tester, book(up: true, hidden: true), page: '2330');
    expect(find.text('損益'), findsOneWidget);
    expect(find.text('+100,000'), findsNothing);
    expect(find.text('20.0%'), findsOneWidget);
    expect(find.textContaining('▲'), findsNothing);
  });
}
