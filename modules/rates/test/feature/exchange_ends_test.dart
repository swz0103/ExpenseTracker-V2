import 'package:design/places/flag_mark.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';
import 'package:ledger_rates/src/feature/exchange_ends.dart';

import '../support/screen.dart';

void main() {
  Future<List<String>> show(
    WidgetTester tester,
    Exchange asked, {
    double? worth = 0.2,
    double scale = 1,
  }) async {
    final did = <String>[];
    await onCard(
      tester,
      ExchangeEnds(
        asked: asked,
        worth: worth,
        onSum: () => did.add('sum'),
        onSwap: () => did.add('swap'),
      ),
      scale: scale,
    );
    return did;
  }

  const thousand = Exchange(code: 'JPY');

  testWidgets('NT\$ on the left, what it is on the right, and between them '
      'the button that turns them round', (tester) async {
    final did = await show(tester, thousand);
    final ours = tester.getCenter(find.text('1,000'));
    final theirs = tester.getCenter(find.text('5,000'));
    final swap = tester.getCenter(find.byTooltip('對調'));
    expect(ours.dx, lessThan(swap.dx));
    expect(swap.dx, lessThan(theirs.dx));
    expect(
      tester.getCenter(find.byType(FlagMark)).dx,
      inExclusiveRange(swap.dx, theirs.dx),
    );
    await tester.tap(find.text('1,000'));
    await tester.tap(find.byTooltip('對調'));
    // What it comes to cannot be typed.
    await tester.tap(find.text('5,000'));
    expect(did, ['sum', 'swap']);
  });

  testWidgets('turned round, the currency is typed and NT\$ worked out', (
    tester,
  ) async {
    final did = await show(tester, thousand.turned());
    final theirs = tester.getCenter(find.text('1,000'));
    expect(theirs.dx, lessThan(tester.getCenter(find.text('200.0')).dx));
    await tester.tap(find.text('200.0'));
    expect(did, isEmpty);
    await tester.tap(find.text('1,000'));
    expect(did, ['sum']);
  });

  testWidgets('each end is read out as one, the typed one as a button', (
    tester,
  ) async {
    await show(tester, thousand);
    expect(
      tester.getSemantics(find.bySemanticsLabel('新台幣 1,000')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('換成日圓 5,000')),
      isSemantics(isButton: false, hasTapAction: false),
    );
  });

  testWidgets('with no rate there is a dash, not a sum', (tester) async {
    await show(tester, thousand, worth: null);
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('with large text one is under the other', (tester) async {
    await show(tester, thousand, scale: 2);
    final ours = tester.getCenter(find.text('1,000'));
    final swap = tester.getCenter(find.byTooltip('對調'));
    final theirs = tester.getCenter(find.text('5,000'));
    expect(ours.dy, lessThan(swap.dy));
    expect(swap.dy, lessThan(theirs.dy));
  });
}
