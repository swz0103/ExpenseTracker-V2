import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/charts/bar_scale.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/market_section.dart';
import 'package:design/components.dart' show FigureCard, Unbroken;
import 'package:design/spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/android_text_scale.dart';
import '../../../../support/large_book.dart';
import '../../../../support/layout_checks.dart';
import '../../../../support/places.dart';

/// 總覽's 投資行情: red is spending's colour on the page as well as a
/// rise's (紅漲綠跌), so a move carries ▲ 漲 or ▼ 跌 on screen and is
/// read 漲 or 跌, never 正 or 負.
void main() {
  setUpAll(loadFonts);

  testWidgets('當日損益 and each holding say rise or fall in signs '
      'and words', (tester) async {
    final ledger = demoLedger();
    final change = ledger.holdings.dayChange;
    expect(change, isNot(0));
    final semantics = tester.ensureSemantics();
    await show(tester, 360, 1, book: ledger, everyBlock: true);
    // The arrow on the figure, the word under it.
    expect(
      find.textContaining(change > 0 ? '▲\u00A0' : '▼\u00A0'),
      findsWidgets,
    );
    expect(find.textContaining(change > 0 ? '當日漲 ' : '當日跌 '), findsOneWidget);
    // Each holding's move: an arrow, no bare sign.
    Finder inSection(Finder f) =>
        find.descendant(of: find.byType(MarketSection), matching: f);
    expect(
      inSection(find.textContaining(RegExp('^[▲▼]\u00A0\\d'))),
      findsWidgets,
    );
    expect(inSection(find.textContaining(RegExp(r'^[+−]\d'))), findsNothing);
    final labels = [
      for (final node
          in find.semantics.byPredicate((n) => n.label.isNotEmpty).evaluate())
        node.label,
    ];
    final said = labels.where((l) => l.contains('當日損益')).join('\n');
    expect(said, contains(change > 0 ? '漲 ' : '跌 '));
    for (final label in labels) {
      expect(label, isNot(matches(RegExp(r'(^|\s)[正負] \d'))), reason: label);
    }
    semantics.dispose();
  });

  // A fall once read 當日跌 +0.8%, the sign against the word. One
  // holding of 1,000 shares at 1,000 moved 8 a share: 8,000 of the
  // 1,008,000 (a fall) or 992,000 (a rise) it was worth, 0.8% either way.
  for (final (move, words) in [
    (-8.0, '當日跌 0.8%'),
    (8.0, '當日漲 0.8%'),
    (0.0, '當日 0.0%'),
  ]) {
    testWidgets('a move of $move a share reads 「$words」, on screen '
        'and to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await _showMarket(tester, _oneHolding(move));
      expect(find.text(words), findsOneWidget);
      expect(find.textContaining('%'), findsOneWidget);
      expect(find.textContaining(RegExp(r'當日\S* [+−-]')), findsNothing);
      // The card is read as one: its line says the same words.
      final said = [
        for (final node
            in find.semantics
                .byPredicate((n) => n.label.contains('當日損益'))
                .evaluate())
          node.label,
      ];
      expect(said, hasLength(1));
      expect(said.single.split('\n'), contains(words), reason: said.single);
      semantics.dispose();
    });
  }

  testWidgets('a stock whose close is of an earlier day is out of the day\'s '
      'figure and of what it is a share of, and is said to be', (tester) async {
    await _showMarket(tester, _oneLate(DateTime.utc(2026, 10, 16)));
    // 1,000 shares of 2330 fell 8 to 1,000: 8,000 of 1,008,000 is 0.79%.
    // With the 1,000,000 of 0050, still of the day before, it read 0.4%.
    expect(find.text('▼\u00A08,000'), findsWidgets);
    expect(find.text('當日跌 0.8%'), findsOneWidget);
    expect(find.text('10/17 收盤'), findsOneWidget);
    expect(find.text('1 檔尚未更新'), findsOneWidget);
  });

  testWidgets('with every close of the day nothing is said to be late, nor '
      'of a stock no longer traded', (tester) async {
    await _showMarket(tester, _twoHoldings(-8));
    expect(find.textContaining('尚未更新'), findsNothing);
    // Its last close two months before.
    await _showMarket(tester, _oneLate(DateTime.utc(2026, 8, 17)));
    expect(find.textContaining('尚未更新'), findsNothing);
    expect(find.text('當日跌 0.8%'), findsOneWidget);
  });

  testWidgets('no holding with a close of the day: no figure rather than a '
      'move of nothing', (tester) async {
    await _showMarket(tester, _allLate());
    expect(find.text('1 檔尚未更新'), findsOneWidget);
    expect(find.textContaining('0.0%'), findsNothing);
  });

  // The dots hide which way the book moved; the line under them
  // once said 當日漲 or 當日跌 and the dots were red or green. The share
  // stays, as every share does with amounts hidden (hidden_amounts_test).
  // With two holdings or more, each row's bar once still went
  // left or right in red or green, and the line of the one picked gave
  // its 累計 dots in the gain's colour; one holding draws no bar, so the
  // test holds two, one up and one down, and picks each.
  for (final move in [-8.0, 8.0]) {
    testWidgets('with amounts hidden a move of $move gives no '
        'direction, in words, colour, bar or to a screen reader', (
      tester,
    ) async {
      final ledger = _twoHoldings(move)..amounts.toggle();
      final semantics = tester.ensureSemantics();
      await _showMarket(tester, ledger);
      expect(find.textContaining(RegExp(r'^當日 \d')), findsOneWidget);
      void noDirection() {
        expect(find.byType(AxisBar), findsNothing);
        expect(find.textContaining(RegExp('[漲跌▲▼]')), findsNothing);
        for (final (words, color) in _coloured(tester)) {
          if (!words.contains('•')) continue;
          expect(color, isNot(AppColors.rise), reason: words);
          expect(color, isNot(AppColors.fall), reason: words);
        }
        final labels = [
          for (final node
              in find.semantics
                  .byPredicate((n) => n.label.isNotEmpty)
                  .evaluate())
            node.label,
        ];
        for (final label in labels) {
          expect(label, isNot(contains(RegExp('[漲跌]'))), reason: label);
        }
      }

      noDirection();
      // Each holding picked in turn: the line under the rows for it.
      await tester.tap(find.text('台積電'));
      await tester.pumpAndSettle();
      expect(find.textContaining('累計 '), findsOneWidget);
      noDirection();
      await tester.tap(find.text('元大台灣50'));
      await tester.pumpAndSettle();
      expect(find.textContaining('累計 '), findsOneWidget);
      noDirection();
      semantics.dispose();
    });
  }

  testWidgets('with amounts shown two holdings are a bar each, the one '
      'picked in its colour', (tester) async {
    await _showMarket(tester, _twoHoldings(-8));
    expect(find.byType(AxisBar), findsNWidgets(2));
    await tester.tap(find.text('台積電'));
    await tester.pumpAndSettle();
    final colours = [
      for (final (words, color) in _coloured(tester))
        if (words.contains('（')) color,
    ];
    expect(colours, contains(AppColors.ofMarket(100000)));
  });

  testWidgets('with amounts hidden the move is dots alone', (tester) async {
    final ledger = demoLedger()..amounts.toggle();
    await show(tester, 360, 1, book: ledger, everyBlock: true);
    expect(find.textContaining(RegExp(r'^[▲▼]\s')), findsNothing);
    expect(find.byType(Scaffold), findsWidgets);
  });

  // The two cards were measured only above 100%, so at
  // 100% a book worth billions kept them side by side on a small phone,
  // its figure shrunk to fit half the row.
  testWidgets('at 320 dp and 100% a book worth billions puts its two '
      'cards one under the other', (tester) async {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 20),
      accounts: const [],
      categories: [],
      entries: const [],
      holdings: const [
        Holding(
          '2330',
          '台積電',
          shares: 3000000,
          price: 1000,
          cost: 2000000000,
          change: 0,
        ),
      ],
      budgets: const [],
      recurring: const [],
      moves: {'2330': 8},
      quotedOn: DateTime.utc(2026, 10, 17),
    );
    await _showMarket(tester, ledger, width: 320, scaler: TextScaler.noScaling);
    final cards = find.descendant(
      of: find.byType(MarketSection),
      matching: find.byType(FigureCard),
    );
    expect(cards, findsNWidgets(2));
    expect(
      tester.getTopLeft(cards.last).dy,
      greaterThan(tester.getBottomLeft(cards.first).dy - 1),
    );
  });

  testWidgets('a stock whose close is of an earlier day, or typed by hand, '
      'or whose move no exchange told, has a dash for it', (tester) async {
    Ledger of({
      DateTime? older,
      Set<String> typed = const {},
      bool told = true,
    }) => Ledger(
      today: DateTime.utc(2026, 10, 20),
      accounts: const [],
      categories: [],
      entries: const [],
      holdings: const [
        Holding(
          '2330',
          '台積電',
          shares: 1000,
          price: 1000,
          cost: 900000,
          change: 0,
        ),
        Holding(
          '0050',
          '元大台灣50',
          shares: 1000,
          price: 100,
          cost: 120000,
          change: 0,
        ),
      ],
      budgets: const [],
      recurring: const [],
      moves: {'2330': 8, if (typed.isEmpty && told) '0050': 2},
      quotedOn: DateTime.utc(2026, 10, 17),
      quoteDays: {'0050': ?older},
      typedQuotes: typed,
    );
    for (final (ledger, dashes, sum) in [
      (of(), 0, '10,000'),
      (of(older: DateTime.utc(2026, 9, 26)), 1, '8,000'),
      (of(typed: {'0050'}), 1, '8,000'),
      (of(told: false), 1, '8,000'),
    ]) {
      await _showMarket(
        tester,
        ledger,
        width: 360,
        scaler: TextScaler.noScaling,
      );
      expect(find.text('—'), findsNWidgets(dashes));
      expect(
        find.descendant(
          of: find.byType(FigureCard).first,
          matching: find.text('▲\u00A0$sum'),
        ),
        findsOneWidget,
      );
    }
  });

  // Each holding's move sat in a column of a fixed 50 dp,
  // a plain Text: at 100% 「▲ 22,500」 put the arrow on a line of its own,
  // and 「▼ 1,235,000」 broke inside its digits. A large book's moves run
  // to eight digits (withLarge).
  for (final width in [320.0, 360.0]) {
    for (final (text, scaler) in [
      (1.0, null),
      (1.3, null),
      (1.5, null),
      (2.0, const AndroidTextScaler200()),
    ]) {
      testWidgets('at $width dp and ${(text * 100).round()}% each '
          'move keeps its arrow and its digits on one line', (tester) async {
        for (final hidden in [false, true]) {
          final ledger = largeLedger();
          if (hidden) ledger.amounts.toggle();
          await _showMarket(
            tester,
            ledger,
            width: width,
            scaler: scaler ?? TextScaler.linear(text),
          );
          expect(tester.takeException(), isNull);
          // Each in turn picked: the line under the rows for it too.
          for (final holding in [find.text('台積電'), find.text('元大台灣50')]) {
            await tester.tap(holding.first);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(_apart(tester), isEmpty, reason: 'hidden: $hidden');
          }
          if (!hidden) {
            expect(find.text('▼\u00A01,235,000'), findsOneWidget);
          }
        }
      });
    }
  }
}

/// The moves on screen whose arrow and figure are not on one line, or
/// whose figure is broken across lines ([Unbroken], as [wrapped] finds).
List<String> _apart(WidgetTester tester) {
  final found = <String>[];
  for (final box in tester.renderObjectList<RenderParagraph>(
    find.descendant(
      of: find.byType(MarketSection),
      matching: find.byType(RichText),
    ),
  )) {
    final plain = box.text.toPlainText();
    for (final move in RegExp(r'[▲▼]\s*[\d,.]+').allMatches(plain)) {
      final range = TextRange(start: move.start, end: move.end);
      if (linesOf(box, range) > 1) found.add(range.textInside(plain));
    }
    for (final run in Unbroken.runs(plain)) {
      if (linesOf(box, run) > 1) found.add(run.textInside(plain));
    }
  }
  return found;
}

/// A book holding 1,000 shares of 2330 at 1,000, its last close [move]
/// a share from the one before.
Ledger _oneHolding(double move) => Ledger(
  today: DateTime.utc(2026, 10, 20),
  accounts: const [],
  categories: [],
  entries: const [],
  holdings: const [
    Holding('2330', '台積電', shares: 1000, price: 1000, cost: 900000, change: 0),
  ],
  budgets: const [],
  recurring: const [],
  moves: {'2330': move},
  quotedOn: DateTime.utc(2026, 10, 17),
);

/// [_oneHolding], and 1,000 shares of 0050 at 100, bought at 120,000,
/// its last close 2 a share up: one holding up and one down on the day.
Ledger _twoHoldings(double move) => Ledger(
  today: DateTime.utc(2026, 10, 20),
  accounts: const [],
  categories: [],
  entries: const [],
  holdings: const [
    Holding('2330', '台積電', shares: 1000, price: 1000, cost: 900000, change: 0),
    Holding(
      '0050',
      '元大台灣50',
      shares: 1000,
      price: 100,
      cost: 120000,
      change: 0,
    ),
  ],
  budgets: const [],
  recurring: const [],
  moves: {'2330': move, '0050': -move / 4},
  quotedOn: DateTime.utc(2026, 10, 17),
);

/// [_oneHolding] down 8, and 10,000 shares of 0050 at 100 whose close is of
/// [day], up 2 then.
Ledger _oneLate(DateTime day) => Ledger(
  today: DateTime.utc(2026, 10, 20),
  accounts: const [],
  categories: [],
  entries: const [],
  holdings: const [
    Holding('2330', '台積電', shares: 1000, price: 1000, cost: 900000, change: 0),
    Holding(
      '0050',
      '元大台灣50',
      shares: 10000,
      price: 100,
      cost: 900000,
      change: 0,
    ),
  ],
  budgets: const [],
  recurring: const [],
  moves: const {'2330': -8, '0050': 2},
  quotedOn: DateTime.utc(2026, 10, 17),
  quoteDays: {'2330': DateTime.utc(2026, 10, 17), '0050': day},
);

/// A book whose one stock has a close of the day before the newest, which
/// was of a stock sold since.
Ledger _allLate() => Ledger(
  today: DateTime.utc(2026, 10, 20),
  accounts: const [],
  categories: [],
  entries: const [],
  holdings: const [
    Holding('2330', '台積電', shares: 1000, price: 1000, cost: 900000, change: 0),
  ],
  budgets: const [],
  recurring: const [],
  moves: const {'2330': -8},
  quotedOn: DateTime.utc(2026, 10, 17),
  quoteDays: {'2330': DateTime.utc(2026, 10, 16)},
);

/// Every run of words drawn, [Text.rich]'s spans among them, with the
/// colour it is drawn in.
List<(String, Color?)> _coloured(WidgetTester tester) {
  final found = <(String, Color?)>[];
  for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
    void visit(InlineSpan span, Color? color) {
      if (span is! TextSpan) return;
      final own = span.style?.color ?? color;
      if (span.text != null) found.add((span.text!, own));
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child, own);
      }
    }

    visit(text.text, null);
  }
  return found;
}

Future<void> _showMarket(
  WidgetTester tester,
  Ledger ledger, {
  double? width,
  TextScaler? scaler,
}) async {
  if (width != null) {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      builder: (context, child) => scaler == null
          ? child!
          : MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: scaler),
              child: child!,
            ),
      home: Scaffold(
        body: SingleChildScrollView(
          // As wide a margin as 總覽 gives it.
          padding: const EdgeInsets.symmetric(horizontal: Space.s5),
          child: MarketSection(
            ledger: ledger,
            nav: Nav(
              open: (_) {},
              back: () {},
              compose: ({type = EntryType.expense, entry, draft}) async {},
              showEntry: (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
