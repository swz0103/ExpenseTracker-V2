import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/claim_card.dart';

import '../support/screen.dart';

void main() {
  Future<void> won(WidgetTester tester, List<String> numbers) => onCard(
    tester,
    ClaimCard(
      scopeOf(FakeBook([for (final n in numbers) bought(n)])).checkOf(autumn),
    ),
  );

  testWidgets('a prize above 五獎 is sent to a bank, which pays them all: a '
      'convenience store pays 五獎 and 六獎 only', (tester) async {
    // 六獎 and 五獎.
    await won(tester, ['AA00000005', 'AB00006005']);
    expect(find.text('帶發票和身分證到超商、全聯、第一銀行或農漁會'), findsOneWidget);
    // 四獎, with a 六獎 beside it.
    await won(tester, ['AA00000005', 'AB00096005']);
    expect(find.text('帶發票和身分證到超商、全聯、第一銀行或農漁會'), findsNothing);
    expect(find.text('帶發票和身分證到第一銀行或彰化銀行，超商、全聯只兌五獎和六獎'), findsOneWidget);
  });

  testWidgets('the stamp duty is told from 五獎 up', (tester) async {
    await won(tester, ['AA00000005']);
    expect(find.text('印花稅'), findsNothing);
    await won(tester, ['AB00006005']);
    expect(find.text('印花稅'), findsOneWidget);
    expect(find.text('五獎以上要付 0.4%，在「統一發票兌獎」App 設好帳戶就不用'), findsOneWidget);
    expect(find.text('所得稅'), findsNothing);
  });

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
