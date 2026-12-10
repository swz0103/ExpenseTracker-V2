import 'dart:async';

import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_queue.dart';
import 'package:expense_tracker/src/core/ledger/trash_clock.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';

/// A data source that records what it is given and can be made to refuse.
final class _Source implements LedgerDataSource {
  _Source(this.fresh);

  final Ledger fresh;
  final kept = <String>[];
  var loads = 0;
  var failNext = 0;
  var failLoad = false;

  /// Held by a test to make [keep] take time.
  Completer<void>? hold;

  @override
  Future<void> keep(WriteBatch batch) async {
    await hold?.future;
    if (failNext > 0) {
      failNext--;
      throw const DataSourceException('closed');
    }
    kept.add([for (final e in batch.entries) e.id].join(','));
  }

  /// Held by a test to make [load] take time.
  Completer<void>? loadHold;

  @override
  Future<Ledger> load() async {
    loads++;
    await loadHold?.future;
    if (failLoad) throw const DataSourceException('unreadable');
    return fresh;
  }
}

void main() {
  late Ledger fresh;
  late _Source source;
  late ValueNotifier<LedgerProblem?> problem;
  late List<Ledger> reloaded;
  late WriteQueue queue;

  WriteBatch one(String id) => WriteBatch(
    entries: [
      Entry(
        id: id,
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.expense,
        amount: 10,
        account: 'a',
      ),
    ],
  );

  setUp(() {
    fresh = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('a', 'A', AccountKind.bank, 0)],
      categories: [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    source = _Source(fresh);
    problem = ValueNotifier<LedgerProblem?>(null);
    reloaded = [];
    queue = WriteQueue(source, problem: problem, onReloaded: reloaded.add);
  });

  test('changes reach the data source in the order they were made', () async {
    queue.enqueue(one('1'));
    queue.enqueue(one('2'));
    queue.enqueue(one('3'));
    await queue.settled;
    expect(source.kept, ['1', '2', '3']);
    expect(problem.value, isNull);
    expect(source.loads, 0);
    expect(reloaded, isEmpty);
  });

  test('a change with nothing in it is not sent', () async {
    queue.enqueue(WriteBatch());
    await queue.settled;
    expect(source.kept, isEmpty);
  });

  test('a refused change is reported, then the book is read back', () async {
    source.failNext = 1;
    queue.enqueue(one('1'));
    await queue.settled;
    expect(
      problem.value,
      isA<KeepFailed>().having(
        (p) => p.cause,
        'cause',
        isA<DataSourceException>(),
      ),
    );
    expect(source.loads, 1);
    expect(reloaded, [fresh]);
  });

  test('the book is read back once nothing else is waiting', () async {
    source.failNext = 1;
    source.hold = Completer<void>();
    queue.enqueue(one('1')); // refused
    queue.enqueue(one('2'));
    queue.enqueue(one('3'));
    source.hold!.complete();
    await queue.settled;
    expect(source.kept, ['2', '3']);
    // One read after the last, not one for the refusal in the middle.
    expect(source.loads, 1);
    expect(reloaded, hasLength(1));
  });

  test(
    'a change queued behind a refused one is kept before the read-back',
    () async {
      source.failNext = 1;
      queue.enqueue(one('1'));
      // Enqueued before the first has finished: its own turn comes first,
      // so the read-back waits until it has been kept as well.
      queue.enqueue(one('2'));
      await queue.settled;
      expect(source.kept, ['2']);
      expect(source.loads, 1);
    },
  );

  test(
    'a change made while the book is being read back brings another read',
    () async {
      // DAT-02: 1 is refused, so the book is read back; 2 is made while
      // that read is still going. The read is dropped as older than 2, so
      // once 2 is kept the book must be read again: the screens still
      // show 1, which never reached the data source.
      final reading = Completer<void>();
      source.loadHold = reading;
      source.failNext = 1;
      queue.enqueue(one('1'));
      // Let 1 be refused and the read-back begin.
      await pumpEventQueue();
      expect(source.loads, 1);
      queue.enqueue(one('2'));
      reading.complete();
      source.loadHold = null;
      await queue.settled;
      expect(source.kept, ['2']);
      expect(source.loads, 2);
      expect(reloaded, [fresh]);
    },
  );

  test('a book that cannot be read back is reported and tried again', () async {
    source.failNext = 1;
    source.failLoad = true;
    queue.enqueue(one('1'));
    await queue.settled;
    expect(
      problem.value,
      isA<ReloadFailed>().having(
        (p) => p.cause,
        'cause',
        isA<DataSourceException>(),
      ),
    );
    expect(reloaded, isEmpty);

    // The next change finds the screens still ahead, and reads again.
    source.failLoad = false;
    queue.enqueue(one('2'));
    await queue.settled;
    expect(source.kept, ['2']);
    expect(reloaded, [fresh]);
  });

  test('settled completes once every change has been kept', () async {
    source.hold = Completer<void>();
    queue.enqueue(one('1'));
    var done = false;
    unawaited(queue.settled.then((_) => done = true));
    await Future<void>.delayed(Duration.zero);
    expect(done, isFalse);
    source.hold!.complete();
    await queue.settled;
    expect(done, isTrue);
  });

  test('a good change after a refused one is still kept', () async {
    source.failNext = 1;
    queue.enqueue(one('1'));
    await queue.settled;
    queue.enqueue(one('2'));
    await queue.settled;
    expect(source.kept, ['2']);
  });

  test('the refusals are counted, so a wait can tell whether all was '
      'kept', () async {
    expect(queue.refused, 0);
    queue.enqueue(one('1'));
    await queue.settled;
    expect(queue.refused, 0);
    source.failNext = 1;
    queue.enqueue(one('2'));
    queue.enqueue(one('3'));
    await queue.settled;
    expect(queue.refused, 1);
  });

  test('review 134 #3: a step after the changes kept that throws is noted, '
      'and the changes after it are still kept', () async {
    final before = ErrorLog.instance.entries.length;
    queue
      ..enqueue(one('1'))
      ..whenKept(() => throw StateError('step'));
    var done = false;
    queue
      ..enqueue(one('2'))
      ..whenKept(() => done = true);
    await queue.settled;
    expect(source.kept, ['1', '2']);
    expect(done, isTrue);
    expect(problem.value, isNull);
    expect(ErrorLog.instance.entries.length, before + 1);
  });

  test('review 134 #4: the book read back brings its own trash clock, and '
      'the one before keeps nothing more', () async {
    final day = DateTime.utc(2026, 10, 4);
    var now = day;
    var before = 0;
    var after = 0;
    Ledger book(TrashClock clock, {LedgerDataSource? source}) => Ledger(
      today: day,
      clock: () => now,
      accounts: const [Account('a', 'A', AccountKind.bank, 0)],
      categories: [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      trashClock: clock,
      dataSource: source,
    );
    final old = TrashClock(seen: day, saw: [day], keep: (_) => before++);
    final read = TrashClock(seen: day, saw: [day], keep: (_) => after++);
    final source = _Source(book(read))..failNext = 1;
    final ledger = book(old, source: source);
    ledger.entryCommands.add(one('1').entries.single);
    await ledger.settled;
    expect(source.loads, 1);
    // The day turns: the clock read back looks at it, the one before
    // writes nothing over it.
    now = day.add(const Duration(days: 1));
    ledger.checkDay();
    expect(read.seen, now);
    expect(old.seen, day);
    expect(after, 1);
    // One before still told of a change keeps nothing.
    old.from(now);
    expect(old.seen, now);
    expect(before, 0);
  });
}
