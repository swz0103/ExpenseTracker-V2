import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/entry_view_card.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart' show loadFonts;

/// An entry looked at (stage 1 of the redesign) as pictures, in each
/// look: its colour card with the details on it as chips, then its note:
/// a lunch, and a transfer with a note.
/// When a change to them is meant, run
/// `flutter test --update-goldens test/scenarios/look` and look at the
/// pictures before keeping them.
void main() {
  setUpAll(loadFonts);

  final day = DateTime.utc(2026, 10, 19);
  final lunch = Entry(
    id: 'lunch',
    date: day,
    type: EntryType.expense,
    amount: 120,
    account: 'pay',
    category: '餐飲',
    merchant: '八方雲集',
    tags: const ['公司'],
    note: '午餐',
  );
  final move = Entry(
    id: 'move',
    date: day,
    type: EntryType.transfer,
    amount: 2000,
    account: 'bank',
    to: 'pay',
    note: '月初儲值',
  );
  Ledger book() => Ledger(
    today: day,
    accounts: const [
      Account('pay', 'LINE Pay', AccountKind.wallet, 0),
      Account('bank', '銀行', AccountKind.bank, 0),
    ],
    categories: [Category('餐飲', 'food', 0xFFD08B5B)],
    entries: [lunch, move],
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  for (final (name, dark, contrast) in const [
    ('light', false, false),
    ('dark', true, false),
    ('contrast', false, true),
    ('dark_contrast', true, true),
  ]) {
    testWidgets('an entry looked at, $name', (tester) async {
      Shade.dark = dark;
      Shade.contrast = contrast;
      addTearDown(() => Shade.dark = Shade.contrast = false);
      tester.view.physicalSize = const Size(360, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ledger = book();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(),
          home: Scaffold(
            body: ColoredBox(
              color: AppColors.paper,
              child: Padding(
                padding: const EdgeInsets.all(Space.s4),
                child: Column(
                  children: [
                    for (final (entry, mode) in [
                      (lunch, ComposeMode.expense),
                      (move, ComposeMode.transfer),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.s4),
                        child: EntryView(
                          ledger: ledger,
                          entry: entry,
                          mode: mode,
                          marks: const [],
                          photos: null,
                          receipt: null,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/entry_view_$name.png'),
      );
    });
  }
}
