import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';
import 'package:ledger_rates/src/feature/rate_trend_chart.dart';
import 'package:ledger_rates/src/feature/place_card.dart';
import 'package:ledger_rates/src/feature/rate_trend_page.dart';
import 'package:ledger_rates/src/feature/rates_page.dart';

import '../support/screen.dart';

/// A book whose year comes when [years] is told.
final class _SlowBook extends FakeBook {
  final years = <Completer<RateLine?>>[];

  @override
  Future<RateLine?> yearOf(String code) {
    years.add(Completer());
    return years.last.future;
  }
}

void main() {
  testWidgets('today\'s rate over the line of the year', (tester) async {
    final book = FakeBook(year: yearOfRates());
    final frame = FakeFrame();
    await onScreen(
      tester,
      RateTrendPage(
        scope: scopeOf(book, frame: frame, id: 'USD'),
      ),
    );
    expect(book.did, ['year of USD', 'fetch']);
    expect(find.text('美元'), findsOneWidget);
    expect(find.text('32.32'), findsOneWidget);
    expect(find.byType(RateTrendChart), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    expect(frame.asked, ['back']);
  });

  testWidgets('the line ends on the very rate the page gives, and follows '
      'it', (tester) async {
    // Read at another time than the days: another rate of the last day,
    // and a day after it.
    final read = yearOfRates(to: 0.203);
    final book = FakeBook(
      year: RateLine([
        ...read.days,
        (latest.add(const Duration(days: 1)), 0.204),
      ]),
    );
    await onScreen(tester, RateTrendPage(scope: scopeOf(book, id: 'JPY')));
    RateLine drawn() =>
        tester.widget<RateTrendChart>(find.byType(RateTrendChart)).year;
    expect(find.text('0.1980'), findsOneWidget);
    expect(drawn().days.last, (latest, 0.198));

    final before = drawn();
    book.changed();
    await tester.pump();
    expect(drawn(), same(before));

    final next = latest.add(const Duration(days: 1));
    book
      ..days = RateDays([
        ...book.days.days,
        RatesOn(next, const {'JPY': 0.195}),
      ])
      ..changed();
    await tester.pump();
    expect(find.text('0.1950'), findsOneWidget);
    expect(drawn().days.last, (next, 0.195));
  });

  testWidgets('its card on 匯率, its head, the end of its line and what is '
      'under both are of the same rate', (tester) async {
    final at = DateTime(2026, 12, 26, 14, 5);
    final now = latest.add(const Duration(days: 1));
    final book = FakeBook(
      year: yearOfRates(to: 0.203),
      days: weekOfRates().withNow(
        RatesOn(now, const {'JPY': 0.19712}, at: {'JPY': at.toUtc()}),
      ),
    );
    const foot = '漲跌比上週 · 即匯站 12/26 14:05';
    await onScreen(tester, RatesPage(scope: scopeOf(book)));
    expect(
      find.descendant(
        of: find.byType(PlaceCard).first,
        matching: find.text('0.1971'),
      ),
      findsOneWidget,
    );
    expect(find.text(foot), findsOneWidget);

    await onScreen(tester, RateTrendPage(scope: scopeOf(book, id: 'JPY')));
    expect(find.text('0.1971'), findsOneWidget);
    expect(find.text(foot), findsOneWidget);
    final line = tester
        .widget<RateTrendChart>(find.byType(RateTrendChart))
        .year;
    expect(line.days.last, (now, 0.19712));
  });

  testWidgets('come back to, it looks for the rate again', (tester) async {
    final book = FakeBook(year: yearOfRates());
    await onScreen(tester, RateTrendPage(scope: scopeOf(book)));
    backToApp(tester);
    expect(book.did, ['year of JPY', 'fetch', 'fetch']);
    await onScreen(tester, const SizedBox());
    backToApp(tester);
    expect(book.did, hasLength(3), reason: 'closed, no more');
  });

  testWidgets('a line of an earlier time says how far it goes', (tester) async {
    final year = yearOfRates();
    for (final old in [false, true]) {
      await onScreen(
        tester,
        RateTrendPage(
          key: UniqueKey(),
          scope: scopeOf(
            FakeBook(year: RateLine(year.days, old: old)),
            id: 'USD',
          ),
        ),
      );
      expect(find.byType(RateTrendChart), findsOneWidget);
      expect(find.text('沒有連上，走勢到 12/25'), old ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('opened on none, it is of the one last looked at', (
    tester,
  ) async {
    final book = FakeBook(year: yearOfRates());
    await onScreen(tester, RateTrendPage(scope: scopeOf(book)));
    expect(book.did, ['year of JPY', 'fetch']);
  });

  testWidgets('while it is read the page waits; when it cannot be, it says '
      'so and tries again', (tester) async {
    final book = _SlowBook();
    await onScreen(
      tester,
      RateTrendPage(scope: scopeOf(book, id: 'JPY')),
      settle: false,
    );
    expect(find.bySemanticsLabel('讀取走勢…'), findsOneWidget);
    book.years.single.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('現在讀不到走勢'), findsOneWidget);
    await tester.tap(find.text('再試一次'));
    await tester.pump();
    expect(find.bySemanticsLabel('讀取走勢…'), findsOneWidget);
    book.years.last.complete(yearOfRates());
    await tester.pumpAndSettle();
    expect(find.byType(RateTrendChart), findsOneWidget);
  });

  testWidgets('a line of one day is none, and closed before it comes nothing '
      'breaks', (tester) async {
    final book = _SlowBook()..canFetch = false;
    await onScreen(
      tester,
      RateTrendPage(scope: scopeOf(book, id: 'JPY')),
      settle: false,
    );
    book.years.single.complete(RateLine([(latest, 0.2)]));
    await tester.pumpAndSettle();
    expect(find.text('現在讀不到走勢'), findsOneWidget);
    expect(find.text('再試一次'), findsNothing);

    final closed = _SlowBook();
    await onScreen(
      tester,
      RateTrendPage(
        scope: scopeOf(closed, id: 'USD'),
        key: UniqueKey(),
      ),
      settle: false,
    );
    await onScreen(tester, const SizedBox());
    closed.years.single.complete(yearOfRates());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
