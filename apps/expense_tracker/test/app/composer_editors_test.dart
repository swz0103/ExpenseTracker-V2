import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/composer_editors.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/flow_messages.dart';
import 'package:expense_tracker/src/features/accounts/forms/account_editor.dart';
import 'package:expense_tracker/src/features/categories/forms/category_editor.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 記一筆 reaches the accounts and the categories only through what app/
/// hands it (rule A2, review 138 R138-4).
void main() {
  test('the editors are the accounts\' and the categories\' own', () {
    expect(composerEditors.ensureAccount, same(ensureAccount));
    expect(composerEditors.categoryEditor, same(showCategoryEditor));
  });

  testWidgets('a book without an account is offered one before the form', (
    tester,
  ) async {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  openComposer(context, ledger, editors: composerEditors),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(FlowWords.needAccount), findsOneWidget);
    expect(find.byType(Composer), findsNothing);
  });
}
