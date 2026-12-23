import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/recap_row.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart' as places;
import '../support/places.dart' show go;

/// 首頁's way to 月結回顧.
void main() {
  late OverviewSettings overview;
  late List<YearMonth> opened;
  setUp(() {
    overview = OverviewSettings();
    opened = [];
  });

  Future<void> show(WidgetTester tester, Ledger ledger) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: RecapRow(ledger: ledger, overview: overview, onOpen: opened.add),
      ),
    ),
  );

  Ledger on(int month, int day) =>
      demoLedger(today: DateTime.utc(2026, month, day));

  testWidgets('on the first three days of a month, the month just over; a '
      'tap opens it', (tester) async {
    for (final day in [1, 2, 3]) {
      await show(tester, on(10, day));
      expect(find.text('9 月回顧'), findsOneWidget, reason: '$day');
    }
    await go(tester, ['9 月回顧']);
    expect(opened, [YearMonth(2026, 9)]);
    await show(tester, on(10, 4));
    expect(find.textContaining('月回顧'), findsNothing);
  });

  testWidgets('a month nothing was written down in has none', (tester) async {
    await show(tester, emptyLedger(today: DateTime.utc(2026, 10, 2)));
    expect(find.textContaining('月回顧'), findsNothing);
  });

  testWidgets('the cross puts it away until the next month', (tester) async {
    await show(tester, on(9, 2));
    await tester.tap(find.byTooltip('收起這個月的回顧'));
    await tester.pumpAndSettle();
    expect(find.textContaining('月回顧'), findsNothing);
    expect(overview.recapClosed, '2026-08');
    expect(opened, isEmpty);
    await show(tester, on(10, 2));
    expect(find.text('9 月回顧'), findsOneWidget);
  });

  testWidgets('from 首頁 to the page of the month, and back', (tester) async {
    await places.show(tester, 360, 1, height: 800, book: on(10, 2));
    await go(tester, ['9 月回顧']);
    expect(find.text('存下多少'), findsOneWidget);
    await go(tester, ['~返回']);
    expect(find.text('9 月回顧'), findsOneWidget);
    expect(find.text('存下多少'), findsNothing);
  });
}
