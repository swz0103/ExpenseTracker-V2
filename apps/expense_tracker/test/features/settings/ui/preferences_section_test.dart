import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/platform/preferences.dart';
import 'package:expense_tracker/src/features/overview/forms/overview_cards.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:expense_tracker/src/features/settings/ui/preferences_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("券商手續費折扣 shows the discount and sets another", (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final preferences = Preferences();
    final overview = OverviewSettings();
    final ledger = Ledger(
      today: DateTime(2026, 12, 1),
      accounts: const [],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    addTearDown(ledger.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                preferences.watch(const {PreferenceTopic.look}),
                overview.watch(const {OverviewTopic.homeWidget}),
                ledger.watch(const {}),
              ]),
              builder: (context, _) => AppearanceSection(
                preferences: preferences,
                overviewCards: overviewCards(overview),
                book: ledger.settings,
                setBroker: ledger.settingsCommands.setBroker,
                bookChanges: ledger.watch(const {}),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('券商手續費折扣'), findsOneWidget);
    expect(find.text('6 折'), findsOneWidget);
    // D136: the broker's least fees beside it, as they stand.
    expect(find.text('券商最低手續費'), findsOneWidget);
    expect(find.text('整股 20 元 · 零股 1 元'), findsOneWidget);
    // Its card opens the choices, found by what it says, not where.
    await tester.tap(
      find.ancestor(
        of: find.text('券商手續費折扣'),
        matching: find.byType(SettingCard),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2.8 折'), findsOneWidget);
    // Every choice offered, in its rows (review 16).
    for (final choice in ['不打折', '5 折', '3.8 折', '2 折']) {
      expect(find.text(choice), findsOneWidget, reason: choice);
    }
    expect(find.text('6 折'), findsWidgets);
    await tester.tap(find.text('2.8 折'));
    await tester.pumpAndSettle();
    // Kept in the book (D146), so a backup carries it.
    expect(ledger.settings.broker.discount, 2800);
    expect(find.text('2.8 折'), findsWidgets);
  });
}
