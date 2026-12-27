import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/app/demo/launch.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:expense_tracker/src/features/overview/forms/widget_day_face.dart';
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
    await go(tester, ['Extra 記帳']);
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byKey(Keys.newBook).first);
    await tester.pump(const Duration(seconds: 2));
    final shell = tester.widget<AppShell>(find.byType(AppShell));
    expect(shell.ledger.entries.all, isEmpty);
    expect(shell.ledger.holdings.every, isEmpty);
  });

  testWidgets('a tap on 一鍵記 records it again, and 復原 takes it back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: PreviewLaunch(preferences: SavedChoices()),
      ),
    );
    await tester.pump();
    final face = tester.widget<CombinedFace>(find.byType(CombinedFace));
    final before = face.snapshot?['figure'];
    final usual = face.snapshot!['usual']! as Map<String, Object?>;
    final first = (usual['items']! as List<Object?>).first! as Map;
    face.onRecord!(first['entry']! as String);
    await tester.pump();
    expect(find.text('${first['done']}'), findsNWidgets(2));
    Object? now() => tester
        .widget<CombinedFace>(find.byType(CombinedFace))
        .snapshot?['figure'];
    expect(now(), isNot(before));
    await tester.tap(find.bySemanticsLabel(Words.undo).first);
    await tester.pump();
    expect(find.text('${first['done']}'), findsNothing);
    expect(now(), before);
  });
}
