import 'package:design/glyphs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/capture_tick.dart';

import '../support/screen.dart';

void main() {
  testWidgets('has its ✓ only while on, and is named by its shop', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var on = false;
    await onScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Center(
          child: CaptureTick(
            on: on,
            shop: '早餐店',
            onTap: () => setState(() => on = !on),
          ),
        ),
      ),
    );
    expect(find.byType(GlyphIcon), findsNothing);
    expect(tester.getSize(find.byType(CaptureTick)).height, greaterThan(47));
    await tester.tap(find.bySemanticsLabel('選取 早餐店'));
    await tester.pumpAndSettle();
    expect(find.byType(GlyphIcon), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('選取 早餐店')),
      isSemantics(isSelected: true),
    );
    handle.dispose();
  });
}
