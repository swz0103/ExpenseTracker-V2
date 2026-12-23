import 'package:expense_tracker/src/core/ledger/commands/ledger_context.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('what a command asks for is handed on to the ledger', () {
    final asked = <String>[];
    final problem = ValueNotifier<LedgerProblem?>(null);
    addTearDown(problem.dispose);
    const stamp = (clock: 1, at: Duration(days: 3));
    final context = LedgerContext(
      today: () => DateTime.utc(2026, 10, 4),
      stampTrash: () => stamp,
      trashLetsGo: (since) => since == stamp,
      problem: problem,
      newId: () => 'new',
      changed: (topics) => asked.add('changed ${topics.single.name}'),
      forget: (topics) => asked.add('forget ${topics.single.name}'),
      signal: () => asked.add('signal'),
      keep: (batch) => asked.add('keep ${batch.dropped.single}'),
    );
    expect(context.today, DateTime.utc(2026, 10, 4));
    expect(context.newId(), 'new');
    context
      ..changed(const {Topic.goals})
      ..forget(const {Topic.entries})
      ..signal()
      ..keep(WriteBatch(dropped: const [(Collection.goal, 'g')]));
    expect(asked, [
      'changed goals',
      'forget entries',
      'signal',
      'keep (Collection.goal, g)',
    ]);
    expect(context.stampTrash(), stamp);
    expect(context.trashLetsGo(stamp), isTrue);
    expect(context.trashLetsGo(null), isFalse);
    final refused = NameTaken();
    context.report(refused);
    expect(problem.value, same(refused));
  });
}
