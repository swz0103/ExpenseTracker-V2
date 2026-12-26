import 'package:expense_tracker/src/features/entries/ui/entries_filter_sheet.dart';
import 'package:expense_tracker/src/features/entries/ui/entries_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime.utc(2026, 10, 4);

/// The filters on, as pills under the search: one for each, and its ✕
/// takes only that one off.
void main() {
  testWidgets('a pill for each filter on; its ✕ takes that one off', (
    tester,
  ) async {
    var filter = const EntryFilter(
      kind: KindFilter.expense,
      account: 'bank',
      category: '飲食日常',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => EntriesFilterPills(
              filter: filter,
              accountName: filter.account == null ? null : '日常銀行',
              today: _today,
              onChange: (change) => setState(() => filter = change(filter)),
            ),
          ),
        ),
      ),
    );
    expect(find.text('日常銀行'), findsOneWidget);
    expect(find.text('飲食日常'), findsOneWidget);
    expect(find.text(KindFilter.expense.label), findsOneWidget);

    // The pills come in order: kind, account, category.
    await tester.tap(find.bySemanticsLabel('清除篩選：日常銀行'));
    await tester.pump();
    expect(filter.account, isNull);
    expect(filter.category, '飲食日常', reason: 'only that one is taken off');
    expect(filter.kind, KindFilter.expense);
    expect(find.text('日常銀行'), findsNothing);
  });

  testWidgets('the kind has no pill here while its own is in sight', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EntriesFilterPills(
            filter: const EntryFilter(
              kind: KindFilter.expense,
              category: '飲食日常',
            ),
            withKind: false,
            accountName: null,
            today: _today,
            onChange: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('飲食日常'), findsOneWidget);
    expect(find.text(KindFilter.expense.label), findsNothing);
  });

  testWidgets('no filter on, no pill', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EntriesFilterPills(
            filter: const EntryFilter(),
            accountName: null,
            today: _today,
            onChange: (_) {},
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel(RegExp('^清除篩選')), findsNothing);
  });
}
