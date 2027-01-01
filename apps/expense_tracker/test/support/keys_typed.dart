import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';

/// Taps [box], a number typed on the app's own keys, and types [keys] over
/// what it holds: on the calculator it opens, or on the plain number keys.
/// 完成 keeps it unless [keep] is off, which leaves the keys open.
Future<void> typeIn(
  WidgetTester tester,
  Finder box,
  String keys, {
  bool keep = true,
}) async {
  await tester.ensureVisible(box);
  await tester.pumpAndSettle();
  await tester.tap(box);
  await tester.pumpAndSettle();
  final sum = find.byKey(Keys.calc('C')).evaluate().isNotEmpty;
  for (final key in ['C', ...keys.split(''), if (keep) Words.done]) {
    await tester.tap(find.byKey(sum ? Keys.calc(key) : Keys.pad(key)));
    await tester.pumpAndSettle();
  }
}
