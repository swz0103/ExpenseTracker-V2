import 'package:kernel/kernel.dart';
import 'package:test/test.dart';

import '../support/book.dart';

/// Each stream of a write is posted again from its own earliest change,
/// not the batch's (review 145 R145-2): a record of 2019 and one of this
/// year taken away together left every intent of this year's stream
/// since 2019 posted again.
void main() {
  // A move joins the streams kept under `in`: a rule that reads nothing,
  // so what is posted again is all a test sees.
  final registry = IntentRegistry()
    ..register<Move>(
      IntentSpec(
        type: Move.kind,
        owner: owner,
        rule: const MoveRule(),
        amendable: true,
        touches: (i) => [i.from, i.to],
      ),
    )
    ..amend(
      Amender(
        slot: const SlotId('in'),
        owner: owner,
        order: 1,
        amend: (a) => Lines(a.lines),
        streams: (touched, value, accounts) => [...value! as List<String>],
      ),
    );

  late ({
    Journal journal,
    MemoryPostingStore store,
    Map<IntentId, LedgerIntent> kept,
  })
  b;
  var seq = 0;
  Move move(String id, int y, int m, List<String> streams) => Move(
    id,
    day(m, 1, y),
    ++seq,
    from: bank,
    to: food,
    amount: 10,
    amendments: {'in': streams},
  );
  void keep(Iterable<Move> moves) {
    for (final m in moves) {
      b.kept[m.id] = m;
    }
    expect(b.journal.putAll(moves), isA<Written>());
  }

  int posted(JournalResult r) => (r as Written).report.posted;

  setUp(() {
    seq = 0;
    b = book(with_: registry);
    keep([
      move('x 2019', 2019, 1, ['x']),
      move('x 2020', 2020, 1, ['x']),
      for (var m = 1; m <= 12; m++) move('y 2025-$m', 2025, m, ['y']),
      move('y 2026', 2026, 3, ['y']),
      move('y 2026 later', 2026, 6, ['y']),
    ]);
  });

  test('two taken away years apart: each stream from its own place', () {
    final r = b.journal.putAll(
      const [],
      gone: const [IntentId('x 2019'), IntentId('y 2026')],
    );
    // 'x 2020' and 'y 2026 later'; from 2019 it was every y of 2025 too.
    expect(posted(r), 2);
    expect(b.store.intent(const IntentId('y 2026')), isNull);
    expect(b.store.intentCount, 14);
  });

  test('a stream reached through a later intent is posted from that '
      'intent on; reached earlier after it was read, read again', () {
    keep([
      move('both 2025', 2025, 6, ['x', 'y']),
    ]);
    // y's own change is in 2026; x's in 2019 reaches y in June 2025.
    final r = b.journal.putAll(
      [
        move('y 2026', 2026, 3, ['y']),
      ],
      gone: const [IntentId('x 2019')],
    );
    // x 2020, both 2025, y of July to December 2025, the edit, the later.
    expect(posted(r), 2 + 6 + 2);
  });

  test('a stream posted again from the start posts only its own', () {
    final r = b.journal.putAll(
      const [],
      gone: const [IntentId('y 2026 later')],
      restreams: const ['x'],
    );
    expect(posted(r), 2);
  });
}
