import 'package:design/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

/// The page's switch while it shows [words], such as 「2026 年 10 月」.
Finder shownPeriod(String words) => find.byWidgetPredicate(
  (widget) =>
      widget is PeriodSwitch && (widget.spoken ?? widget.label) == words,
);

/// Swipes the page's switch to what comes [by] on: -1 the one before.
/// [timed] runs from the finger's letting go: how long the swipe itself
/// takes is the test's, not the app's.
Future<void> turnPeriod(WidgetTester tester, int by, {Stopwatch? timed}) async {
  const steps = 10;
  final finger = await tester.startGesture(
    tester.getCenter(find.byType(PeriodSwitch).first),
  );
  for (var i = 1; i <= steps; i++) {
    await finger.moveBy(
      Offset(-300.0 * by / steps, 0),
      timeStamp: Duration(milliseconds: 30 * i),
    );
  }
  timed?.start();
  await finger.up(timeStamp: const Duration(milliseconds: 30 * steps));
  await tester.pumpAndSettle();
  timed?.stop();
}
