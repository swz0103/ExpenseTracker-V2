import 'package:design/keys.dart';
import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart';
import '../../support/seeded_book.dart' show emptyBook;

/// 匯率's sum on the app's calculator: with the currency's own decimals.
void main() {
  Future<void> type(WidgetTester tester, List<String> keys) async {
    for (final key in keys) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pump();
    }
    await tester.tap(find.byKey(Keys.calc(Words.done)));
    await tester.pumpAndSettle();
  }

  testWidgets('a sum of dollars is typed to the cent, one of NT\$ whole', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, 400, 1, height: 1400, book: emptyBook());
    await go(tester, ['帳戶', '美元戶', '匯率', '美元 1,000']);
    await type(tester, ['7', '.', '2', '5']);
    expect(find.bySemanticsLabel('美元 7.25'), findsOneWidget);

    await go(tester, ['~對調', '新台幣 7.25']);
    await type(tester, ['7', '0', '0']);
    expect(find.bySemanticsLabel('新台幣 700'), findsOneWidget);
    semantics.dispose();
  });
}
