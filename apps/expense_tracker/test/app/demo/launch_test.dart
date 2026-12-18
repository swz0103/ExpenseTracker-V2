import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/launch.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart' show go;

void main() {
  testWidgets('建立新帳本 in the preview opens an empty book', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: PreviewLaunch(preferences: SavedChoices()),
      ),
    );
    await tester.pump();
    tester
        .widget<SegmentedButton<PreviewStart>>(
          find.byType(SegmentedButton<PreviewStart>),
        )
        .onSelectionChanged!({PreviewStart.first});
    await tester.pump();
    await go(tester, ['記帳本']);
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byKey(Keys.newBook).first);
    await tester.pump(const Duration(seconds: 2));
    final shell = tester.widget<AppShell>(find.byType(AppShell));
    expect(shell.ledger.entries.all, isEmpty);
    expect(shell.ledger.holdings.every, isEmpty);
  });
}
