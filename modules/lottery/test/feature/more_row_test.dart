import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/feature/more_row.dart';

import '../support/screen.dart';

void main() {
  testWidgets('what there is to say is on a sheet under its name', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await onCard(
      tester,
      MoreRow(label: '怎麼領', builder: (_) => const Text('帶身分證')),
    );
    expect(find.text('帶身分證'), findsNothing);
    expect(
      tester.getSemantics(find.text('怎麼領')),
      isSemantics(label: '怎麼領', isButton: true),
    );
    expect(tester.getSize(find.byType(MoreRow)).height, 48);
    await tester.tap(find.text('怎麼領'));
    await tester.pumpAndSettle();
    expect(find.text('怎麼領'), findsNWidgets(2));
    expect(find.text('帶身分證'), findsOneWidget);
    semantics.dispose();
  });
}
