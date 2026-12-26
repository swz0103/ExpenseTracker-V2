import 'package:design/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

/// The page's switch while it shows [words], such as 「2026 年 10 月」.
Finder shownPeriod(String words) => find.byWidgetPredicate(
  (widget) =>
      widget is PeriodSwitch && (widget.spoken ?? widget.label) == words,
);

/// Swipes the page's switch to what comes [by] on: -1 the one before.
Future<void> turnPeriod(WidgetTester tester, int by) async {
  await tester.fling(
    find.byType(PeriodSwitch).first,
    Offset(-300.0 * by, 0),
    1000,
  );
  await tester.pumpAndSettle();
}
