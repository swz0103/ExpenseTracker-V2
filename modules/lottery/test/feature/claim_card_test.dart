import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/claim_card.dart';

import '../support/screen.dart';

void main() {
  testWidgets('how, with the tax only where a prize comes under it', (
    tester,
  ) async {
    await onCard(
      tester,
      ClaimCard(scopeOf(FakeBook(autumnEntries)).checkOf(autumn)),
    );
    expect(find.textContaining('帶發票和身分證'), findsOneWidget);
    for (final head in ['紙本發票', '載具發票']) {
      expect(find.text(head), findsOneWidget);
    }
    expect(find.text('所得稅'), findsNothing);

    final third = FakeBook([bought('AA10096005')]);
    await onCard(tester, ClaimCard(scopeOf(third).checkOf(autumn)));
    expect(find.text('所得稅'), findsOneWidget);
  });
}
