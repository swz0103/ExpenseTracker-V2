import 'package:design/keys.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/composer_editors.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens 記一筆 over an empty page, on the tab of [type], filled in from
/// [draft], for [day], or to change [entry]; [width] dp wide and tall
/// enough to show all of the form. One opened before is done away with.
Future<void> openSheet(
  WidgetTester tester,
  Ledger ledger, {
  EntryType type = EntryType.expense,
  Entry? entry,
  Entry? draft,
  DateTime? day,
  double width = 420,
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => openComposer(
              context,
              ledger,
              editors: composerEditors,
              type: type,
              entry: entry,
              draft: draft,
              day: day,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Presses [keys] on the keypad under the form, a space between two:
/// `1 2 − 2 0`.
Future<void> pressPad(WidgetTester tester, String keys) async {
  for (final key in keys.split(' ')) {
    await tester.tap(find.byKey(Keys.pad(key)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Presses ✓, wherever it stands.
Future<void> pressSave(WidgetTester tester) async {
  await tester.tap(find.byKey(Keys.save));
  await tester.pumpAndSettle();
}
