// N2 (2026-12-20): 開始使用 · N/4 at the foot of 首頁. Each thing undone has
// a button to where it is done; the card goes by itself once all are done,
// and for good with the cross. A book in use never shows it.
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/start_messages.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:expense_tracker/src/features/overview/model/start_items.dart';
import 'package:expense_tracker/src/features/overview/ui/sections/start_section.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/places.dart' show loadFonts, newLedger;

void main() {
  setUpAll(loadFonts);

  late OverviewSettings settings;
  late BackupSettings backup;
  late List<StartItem> gone;

  setUp(() {
    settings = OverviewSettings();
    backup = BackupSettings();
    gone = [];
  });

  Future<void> show(
    WidgetTester tester,
    Ledger ledger, {
    bool? Function()? backupOn,
    double width = 360,
    double text = 1,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(text),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: Space.s5),
            children: [
              StartSection(
                changes: Listenable.merge([
                  ledger.watch(const {
                    Topic.entries,
                    Topic.accounts,
                    Topic.budgets,
                  }),
                  backup.watch(const {BackupTopic.driveBackup}),
                ]),
                settings: settings,
                entries: ledger.entries,
                accounts: ledger.accounts,
                budgets: ledger.budgets,
                today: () => ledger.today,
                backupOn: backupOn ?? () => backup.driveLinked,
                onStart: gone.add,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Finder button(StartItem item) => find.descendant(
    of: find.byKey(ValueKey(item)),
    matching: find.byType(TextButton),
  );

  void spend(Ledger ledger) => ledger.entryCommands.add(
    Entry(
      id: 'e1',
      date: ledger.today,
      type: EntryType.expense,
      amount: 120,
      account: 'cash',
      category: '飲食',
    ),
  );

  testWidgets('a new book: 0/4, and each button goes to its own place', (
    tester,
  ) async {
    await show(tester, newLedger());
    expect(find.text('開始使用 · 0/4'), findsOneWidget);
    for (final item in StartItem.values) {
      await tester.tap(button(item));
    }
    expect(gone, StartItem.values);
  });

  testWidgets('each done is counted and loses its button at once; with all '
      'four done the card is gone, with nothing pressed', (tester) async {
    final ledger = newLedger();
    await show(tester, ledger);

    spend(ledger);
    await tester.pump();
    expect(find.text(StartWords.heading(1, 4)), findsOneWidget);
    expect(button(StartItem.entry), findsNothing);
    expect(button(StartItem.budget), findsOneWidget);

    ledger.budgetCommands.setBudget(allSpending, 20000);
    await tester.pump();
    expect(find.text(StartWords.heading(2, 4)), findsOneWidget);
    expect(button(StartItem.budget), findsNothing);

    backup.update(driveLinked: true);
    await tester.pump();
    expect(find.text(StartWords.heading(3, 4)), findsOneWidget);
    expect(button(StartItem.backup), findsNothing);

    ledger.accountCommands.setBalance('bank', 52000);
    await tester.pump();
    expect(find.byKey(const ValueKey(StartItem.accounts)), findsNothing);
    expect(find.byType(IconButton), findsNothing);
    // Gone by itself: nothing was kept of it.
    expect(settings.startCardClosed, isFalse);
  });

  testWidgets('the cross closes it for good, and only that is kept', (
    tester,
  ) async {
    final before = settings.plainFields;
    await show(tester, newLedger());
    await tester.tap(find.byTooltip(StartWords.close));
    await tester.pump();
    expect(find.byKey(const ValueKey(StartItem.entry)), findsNothing);
    expect(settings.plainFields, {...before, 'startCardClosed': true});
    // Shown again, such as after a restart, it stays closed.
    await show(tester, newLedger());
    expect(find.byKey(const ValueKey(StartItem.entry)), findsNothing);
  });

  testWidgets('a book in use is not told how to start, whatever it never '
      'set', (tester) async {
    // The demo book with no backup and no budget left.
    final ledger = demoLedger();
    for (final b in ledger.budgets.all) {
      ledger.budgetCommands.removeBudget(b.category);
    }
    await show(tester, ledger);
    expect(find.byKey(const ValueKey(StartItem.budget)), findsNothing);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('where a backup cannot be told on or off, the other three are '
      'listed', (tester) async {
    await show(tester, newLedger(), backupOn: () => null);
    expect(find.text(StartWords.heading(0, 3)), findsOneWidget);
    expect(find.byKey(const ValueKey(StartItem.backup)), findsNothing);
  });

  testWidgets('read out in words: how many are done, and what is', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final ledger = newLedger();
    spend(ledger);
    await show(tester, ledger);
    expect(find.bySemanticsLabel('開始使用，4 件做好 1 件'), findsOneWidget);
    expect(find.bySemanticsLabel('記第一筆，已完成'), findsOneWidget);
    expect(find.bySemanticsLabel(StartWords.usualAccounts), findsOneWidget);
    // Every button says which it is by itself.
    final names = {for (final item in StartItem.values) item.action};
    expect(names, hasLength(StartItem.values.length));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  for (final width in [320.0, 360.0, 412.0]) {
    for (final text in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets('at $width dp and $text times the text, half done: nothing '
          'overflows, and each name stays on its line up to 150%', (
        tester,
      ) async {
        final ledger = newLedger();
        spend(ledger);
        await show(tester, ledger, width: width, text: text);
        expect(tester.takeException(), isNull);
        for (final item in StartItem.values) {
          final name = tester.getSize(find.text(item.label));
          if (text <= 1.5) {
            expect(name.height, lessThan(15 * text * 2), reason: item.label);
          }
        }
        final under = tester.getRect(button(StartItem.budget)).top;
        final beside = tester.getRect(find.text(StartWords.monthBudget)).bottom;
        // Large text puts the button under the name, not against it.
        expect(under >= beside, text > 1.4);
      });
    }
  }
}
