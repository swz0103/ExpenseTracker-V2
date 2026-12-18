import 'dart:ui' show Tristate;

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/widgets/pickers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsData;
import 'package:flutter_test/flutter_test.dart';

/// A screen reader hears which choice is the chosen one, not only the eye
/// by its tint and ring.
void main() {
  final ledger = Ledger(
    today: DateTime.utc(2026, 10, 4),
    accounts: const [
      Account('a', '台新', AccountKind.bank, 0),
      Account('b', '皮夾', AccountKind.cash, 0),
    ],
    categories: [],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  SemanticsData of(WidgetTester tester, String label) =>
      tester.getSemantics(find.text(label).first).getSemanticsData();

  testWidgets('a grid of options says which one is selected', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      OptionGrid<String>(
        options: accountOptions(ledger),
        selected: 'b',
        onPick: (_) {},
      ),
    );
    expect(of(tester, '皮夾').flagsCollection.isSelected, Tristate.isTrue);
    expect(of(tester, '台新').flagsCollection.isSelected, Tristate.isFalse);
    expect(of(tester, '台新').flagsCollection.isButton, isTrue);
    semantics.dispose();
  });

  testWidgets('the accounts to choose from say which one is selected', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      AccountChoices(ledger: ledger, selected: 'a', onPick: (_) {}),
    );
    expect(of(tester, '台新').flagsCollection.isSelected, Tristate.isTrue);
    expect(of(tester, '皮夾').flagsCollection.isSelected, Tristate.isFalse);
    semantics.dispose();
  });
}
