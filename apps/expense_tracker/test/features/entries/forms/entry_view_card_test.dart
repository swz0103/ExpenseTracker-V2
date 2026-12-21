import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/entry_view_card.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart' show go;

/// The card on top of an entry looked at: a long note, its title, is cut
/// to two lines and opened whole with a tap, so it is read without 編輯.
void main() {
  final day = DateTime.utc(2026, 10, 4);
  final note = '長備註' * 90;
  final lunch = Entry(
    id: 'lunch',
    date: day,
    type: EntryType.expense,
    amount: 120,
    account: 'cash',
    category: '飲食',
    note: note,
  );
  final ledger = Ledger(
    today: day,
    accounts: const [Account('cash', '現金', AccountKind.cash, 0)],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: [lunch],
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  testWidgets('a long title is cut to two lines, and opened whole with a '
      'tap', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: EntryViewCard(
              ledger: ledger,
              entry: lunch,
              title: note,
              mode: ComposeMode.expense,
            ),
          ),
        ),
      ),
    );
    Text title() => tester.widget<Text>(find.text(note));
    expect(title().maxLines, 2);
    final cut = tester.getSize(find.text(note)).height;
    await go(tester, [note]);
    expect(title().maxLines, isNot(2));
    expect(tester.getSize(find.text(note)).height, greaterThan(cut * 2));
    await go(tester, [note]);
    expect(title().maxLines, 2);
  });

  Future<void> view(WidgetTester tester, {double text = 1}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(text)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: EntryViewCard(
                  ledger: ledger,
                  entry: lunch,
                  title: '午餐',
                  mode: ComposeMode.expense,
                  chips: const [('帳戶', '現金'), ('商家', '八方雲集')],
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('the details are chips on the card, each read with what it '
      'is', (tester) async {
    final semantics = tester.ensureSemantics();
    await view(tester);
    expect(find.text('飲食 · 支出'), findsOneWidget);
    // The card is read as one sentence, each detail with what it is.
    expect(
      tester.getSemantics(find.text('現金')).label,
      allOf(contains('午餐'), contains('帳戶 現金'), contains('商家 八方雲集')),
    );
    semantics.dispose();
  });

  testWidgets('the amount sits beside the title, and under it with large '
      'words', (tester) async {
    double gap() =>
        tester.getTopLeft(find.text('−120')).dy -
        tester.getTopLeft(find.text('午餐')).dy;
    await view(tester);
    expect(gap().abs(), lessThan(24));
    await view(tester, text: 2);
    expect(gap(), greaterThan(0));
    expect(
      tester.getTopLeft(find.text('−120')).dy,
      greaterThan(tester.getBottomLeft(find.text('午餐')).dy - 1),
    );
  });
}
