import 'package:design/keys.dart';
import 'package:expense_tracker/src/app/reconnected_notice.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/renamed_starters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Batches implements LedgerDataSource {
  final kept = <WriteBatch>[];

  @override
  Future<Ledger> load() => throw StateError('no write fails here');

  @override
  Future<void> keep(WriteBatch batch) async => kept.add(batch);
}

/// What the opening found renamed is kept once it was told, never before.
void main() {
  testWidgets('kept once read, and its category alone; nothing is told or '
      'kept with none found', (tester) async {
    final batches = _Batches();
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: [
        Category('飲食', 'food', 1).withId('c1'),
        Category('雜項', 'other', 1, standsFor: const ['其他支出']).withId('c2'),
      ],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: batches,
    );
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    await tellReconnected(context, ledger, const []);
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.confirm), findsNothing);

    const List<Reconnected> found = [
      (id: 'c2', name: '其他支出', into: '雜項', records: 3),
    ];
    final told = tellReconnected(context, ledger, found);
    await tester.pumpAndSettle();
    expect(find.text('改名的分類已接回'), findsOneWidget);
    await ledger.settled;
    expect(batches.kept, isEmpty);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    await told;
    await ledger.settled;
    final kept = batches.kept.single.categories.single;
    expect((kept.id, kept.name), ('c2', '雜項'));
    expect(kept.standsFor, ['其他支出']);
  });
}
