import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/claim_card.dart';

import '../support/screen.dart';

void main() {
  testWidgets('when and how, with the tax only where a prize comes under '
      'it', (tester) async {
    await onCard(
      tester,
      ClaimCard(scopeOf(FakeBook(autumnEntries)).checkOf(autumn)),
    );
    expect(find.text('2026/12/6 到 2027/3/5，過了就不能領'), findsOneWidget);
    expect(find.textContaining('帶身分證和中獎的發票'), findsOneWidget);
    for (final head in ['什麼時候領', '紙本發票', '載具發票', '同時中好幾個獎']) {
      expect(find.text(head), findsOneWidget);
    }
    expect(find.text('所得稅'), findsNothing);

    final third = FakeBook([bought('AA10096005')]);
    await onCard(tester, ClaimCard(scopeOf(third).checkOf(autumn)));
    expect(find.text('所得稅'), findsOneWidget);
  });
}
