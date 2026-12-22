import 'package:design/words/words.dart';
import 'package:expense_tracker/src/features/entries/forms/fields_fold.dart';
import 'package:expense_tracker/src/features/entries/forms/note_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// 備註 under a transfer and 商家、標籤、備註 under an expense are the same
/// row of the form: going from one kind to the other moves nothing.
void main() {
  setUpAll(loadFonts);

  testWidgets('備註 folded sits where 商家、標籤、備註 does, 48 dp to tap', (
    tester,
  ) async {
    final note = TextEditingController();
    addTearDown(note.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              NoteRow(
                controller: note,
                viewing: false,
                open: false,
                onOpen: () {},
              ),
              FieldsFold(
                viewing: false,
                closed: '商家、標籤、備註',
                open: false,
                onToggle: () {},
                body: const [],
              ),
            ],
          ),
        ),
      ),
    );
    final [one, other] = [
      tester.getRect(find.byType(InkWell).first),
      tester.getRect(find.byType(InkWell).last),
    ];
    expect(one.size, other.size);
    expect(one.height, greaterThanOrEqualTo(48));
    expect(
      tester.getTopLeft(find.text(Words.note)).dx,
      tester.getTopLeft(find.text('商家、標籤、備註')).dx,
    );
  });
}
