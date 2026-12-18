/// A phone set to another language: the app keeps to Traditional
/// Chinese, the framework's own words too, and writes amounts as it
/// always does, grouped by commas, whatever the phone's number format.
library;

import 'package:design/theme.dart' show appLocale;
import 'package:expense_tracker/src/app/app.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final phone in const [
    Locale('en', 'US'),
    // Groups by dots and writes a decimal comma.
    Locale('de', 'DE'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  ]) {
    testWidgets('a phone in $phone: Traditional Chinese, and amounts as '
        'ever', (tester) async {
      tester.platformDispatcher.localesTestValue = [phone];
      tester.platformDispatcher.localeTestValue = phone;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      tester.view.physicalSize = const Size(400, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(ExpenseApp(home: AppShell(ledger: demoLedger())));
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(AppShell));
      expect(Localizations.localeOf(context), appLocale);
      final words = MaterialLocalizations.of(context);
      expect(words.okButtonLabel, '確定');
      expect(words.backButtonTooltip, '返回');
      // October's spending in the demo book, on the overview.
      expect(find.text('17,519'), findsOneWidget);
      expect(find.text('17.519'), findsNothing);
      expect(find.text('總覽'), findsWidgets);
    });
  }
}
