import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/holding_price_legend.dart';

import '../support/fake_investments.dart';

void main() {
  testWidgets('under it how many times was bought, and that it ends on the '
      'last close; not read out', (tester) async {
    final semantics = tester.ensureSemantics();
    await onScreen(tester, const HoldingPriceLegend(buys: 2, last: false));
    expect(find.text('買進 2 次'), findsOneWidget);
    expect(find.textContaining('收盤'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('買進')), findsNothing);
    await onScreen(tester, const HoldingPriceLegend(buys: 0, last: true));
    expect(find.textContaining('買進'), findsNothing);
    expect(find.text('線到最後收盤'), findsOneWidget);
    semantics.dispose();
  });
}
