import 'package:expense_tracker/src/features/entries/forms/note_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

void main() {
  setUpAll(loadFonts);

  Future<void> show(
    WidgetTester tester,
    TextEditingController note, {
    required bool viewing,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: NoteField(controller: note, viewing: viewing),
      ),
    ),
  );

  testWidgets('a note is typed in a box, and looked at as words', (
    tester,
  ) async {
    final note = TextEditingController();
    addTearDown(note.dispose);
    await show(tester, note, viewing: false);
    expect(find.text('寫點備註…'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '跟同事吃飯');
    await show(tester, note, viewing: true);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('跟同事吃飯'), findsOneWidget);
  });

  testWidgets('no note is nothing to look at', (tester) async {
    final note = TextEditingController();
    addTearDown(note.dispose);
    await show(tester, note, viewing: true);
    expect(tester.getSize(find.byType(NoteField)).height, 0);
  });
}
