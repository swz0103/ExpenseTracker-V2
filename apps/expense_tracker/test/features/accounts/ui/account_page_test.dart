import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/widgets/entry_tile.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

void main() {
  testWidgets('a month lists the latest day first, and of one day the last '
      'written first, however many', (tester) async {
    final ledger = ledgerOf(
      today: day(2026, 10, 20),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 350000)],
      entries: [
        for (var i = 0; i < 40; i++)
          entryOf('$i', day(2026, 10, 10), EntryType.expense, 10, 'bank'),
        entryOf('before', day(2026, 10, 9), EntryType.expense, 10, 'bank'),
      ],
    );
    final nav = Nav(
      open: (_) {},
      back: () {},
      compose: ({type = EntryType.expense, entry, draft}) async {},
      showEntry: (_) {},
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountBody(
              ledger: ledger,
              nav: nav,
              account: ledger.account('bank'),
            ),
          ),
        ),
      ),
    );
    expect(
      [
        for (final row in tester.widgetList<EntryRow>(
          find.byType(EntryRow, skipOffstage: false),
        ))
          row.entry.id,
      ],
      [for (var i = 39; i >= 0; i--) '$i', 'before'],
    );
  });
}
