import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../support/captures.dart';

void main() {
  final today = day(2026, 12, 21);
  late Ledger ledger;
  late CaptureCommands captures;
  setUp(() {
    ledger = ledgerOf(today: today, entries: const []);
    captures = ledger.captureCommands;
  });

  Capture of(String id) => ledger.captures.byId(id)!;
  Entry entryFor(Capture c, {int? amount}) => Entry(
    id: c.entryId,
    date: day(2026, 12, 20),
    type: EntryType.expense,
    amount: amount ?? c.amount,
    account: 'bank',
    category: '飲食',
    merchant: c.merchant,
  );

  group('hearing of purchases', () {
    test('keeps each once, however often its message is read', () {
      final a = captureOf('a'), b = captureOf('b', amount: 30);
      expect(captures.hear([a, b]), [a, b]);
      expect(captures.hear([a, b]), isEmpty);
      expect(ledger.captures.all, hasLength(2));
      expect(ledger.entries.all, isEmpty);
    });

    test('one told by another is one purchase, with both places', () {
      captures.hear([captureOf('a', merchant: '')]);
      final again = captureOf(
        'w',
        from: 'wallet',
        at: DateTime.utc(2026, 12, 20, 10, 26),
      );
      expect(captures.hear([again]), isEmpty);
      expect([for (final s in of('a').sources) s.id], ['a', 'w']);
      expect(of('a').merchant, '早餐店');
      // The second message read again adds nothing.
      captures.hear([again]);
      expect(of('a').sources, hasLength(2));
      expect(ledger.captures.all, hasLength(1));
    });

    test('one told by the number a phone pays with is one purchase with '
        "the card's own", () {
      Capture mail() => captureOf('m', from: 'mail');
      captures.hear([captureOf('a', lastFour: '5678')]);
      expect(captures.hear([mail()]), hasLength(1), reason: 'not known yet');

      final known = ledgerOf(
        today: today,
        entries: const [],
        accounts: [
          const Account(
            'cube',
            '日常卡',
            AccountKind.card,
            0,
          ).withFours(['1234', '5678']),
        ],
      );
      known.captureCommands.hear([captureOf('a', lastFour: '5678')]);
      expect(known.captureCommands.hear([mail()]), isEmpty);
      expect(known.captures.all.single.sources, hasLength(2));
    });

    test('one given as one the book has is that one, whatever its day', () {
      captures.hear([captureOf('a', merchant: '')]);
      final told = Capture(
        id: 'a',
        amount: 77,
        at: DateTime.utc(2026, 12, 22),
        merchant: '早餐店',
        sources: const [CaptureSource('b.0', 'bill')],
      );
      expect(captures.hear([told]), isEmpty);
      expect(ledger.captures.all, hasLength(1));
      expect((of('a').amount, of('a').merchant), (75, '早餐店'));
      expect([for (final s in of('a').sources) s.id], ['a', 'b.0']);
    });

    test('two like it through one reader, in one reading, are two', () {
      final heard = captures.hear([
        captureOf('a'),
        captureOf('b', at: DateTime.utc(2026, 12, 20, 10, 25)),
      ]);
      expect(heard, hasLength(2));
    });

    test('two alike in one mail are the two their notices told of', () {
      captures.hear([captureOf('a'), captureOf('b')]);
      final heard = captures.hear([
        captureOf('m.0', from: 'mail', kind: '餐飲'),
        captureOf('m.1', from: 'mail', kind: '餐飲'),
      ]);
      expect(heard, isEmpty);
      expect([for (final s in of('a').sources) s.id], ['a', 'm.0']);
      expect([for (final s in of('b').sources) s.id], ['b', 'm.1']);
      expect((of('a').kind, of('b').kind), ('餐飲', '餐飲'));
    });

    test('one told of again once booked or left out does not wait again', () {
      captures.hear([captureOf('a')]);
      captures.ignore(['a']);
      expect(captures.hear([captureOf('w', from: 'wallet')]), isEmpty);
      expect(ledger.captures.waiting, isEmpty);
    });

    test('one of no amount, or beyond the most kept, is left out', () {
      final heard = captures.hear([
        captureOf('a', amount: 0),
        captureOf('b', amount: 1000000000),
      ]);
      expect(heard, isEmpty);
      expect(ledger.captures.all, isEmpty);
    });
  });

  group('booking', () {
    setUp(() => captures.hear([captureOf('a'), captureOf('b', amount: 30)]));

    test('writes the entries and marks the captures; the undo takes them '
        'out to wait again', () {
      final undo = captures.book([entryFor(of('a')), entryFor(of('b'))]);
      expect([for (final e in ledger.entries.all) e.amount], [75, 30]);
      expect(ledger.captures.waiting, isEmpty);
      undo();
      expect(ledger.entries.all, isEmpty);
      expect(ledger.trash.all, isEmpty);
      expect(ledger.captures.waiting, hasLength(2));
    });

    test('writes several in the order they were spent, whatever the order '
        'given, so a day lists the latest first', () {
      Capture at(String id, int hour) =>
          captureOf(id, amount: hour, at: DateTime.utc(2026, 12, 20, hour));
      final heard = [at('noon', 12), at('night', 20), at('morning', 8)];
      captures
        ..hear(heard)
        ..book([for (final c in heard) entryFor(c)]);
      expect(
        [for (final e in ledger.entries.inMonth(2026, 12)) e.amount],
        [20, 12, 8],
      );
    });

    test('keeps two of one moment in the order given', () {
      final heard = [captureOf('a'), captureOf('b', amount: 30)];
      captures
        ..hear(heard)
        ..book([for (final c in heard) entryFor(c)]);
      expect([for (final e in ledger.entries.all) e.amount], [75, 30]);
    });

    test('one with its entry in the book already is only marked', () {
      ledger.entryCommands.add(entryFor(of('a')));
      captures.book([entryFor(of('a'))]);
      expect(ledger.entries.all, hasLength(1));
      expect(of('a').state, CaptureState.booked);
    });

    test('an entry the rules refuse leaves all of them waiting', () {
      expect(
        () => captures.book([entryFor(of('a')), entryFor(of('b'), amount: 0)]),
        throwsA(isA<RecordRefused>()),
      );
      expect(ledger.entries.all, isEmpty);
      expect(ledger.captures.waiting, hasLength(2));
    });

    test('an undo after the entry was changed leaves it booked', () {
      final undo = captures.book([entryFor(of('a'))]);
      ledger.entryCommands.replace(entryFor(of('a'), amount: 80));
      undo();
      expect(ledger.entries.all.single.amount, 80);
      expect(of('a').state, CaptureState.booked);
    });
  });

  test('an undo after the entry was deleted leaves it booked: the entry is '
      'put back from the trash, never written a second time', () {
    captures.hear([captureOf('a')]);
    final undo = captures.book([entryFor(of('a'))]);
    ledger.entryCommands.removeAll([of('a').entryId]);
    undo();
    expect(of('a').state, CaptureState.booked);
    expect(ledger.trash.all.single.entry.id, of('a').entryId);
  });

  test('left out, no entry is written; the undo has it wait again', () {
    captures.hear([captureOf('a')]);
    final undo = captures.ignore(['a'])!;
    expect(ledger.entries.all, isEmpty);
    expect(of('a').state, CaptureState.ignored);
    expect(captures.ignore(['a', '無']), isNull);
    undo();
    expect(of('a').state, CaptureState.waiting);
    // Done twice, or once it was booked since, it changes nothing.
    captures.book([entryFor(of('a'))]);
    undo();
    expect(of('a').state, CaptureState.booked);
  });

  group('one written in 記一筆', () {
    setUp(() => captures.hear([captureOf('a'), captureOf('b', amount: 30)]));

    test('is booked, and waits again once its entry is taken back', () {
      final entry = entryFor(of('a'), amount: 70);
      ledger.entryCommands.add(entry);
      final undo = captures.settle([entry.id, '別的'])!;
      expect(of('a').state, CaptureState.booked);
      expect(of('b').state, CaptureState.waiting);
      // Its entry still in the book: booked it stays.
      undo();
      expect(of('a').state, CaptureState.booked);
      ledger.entryCommands.takeBack([entry]);
      undo();
      expect(of('a').state, CaptureState.waiting);
    });

    test('of none that was heard of settles nothing', () {
      expect(captures.settle(['e1', 'capture-z']), isNull);
    });
  });

  group('one done with', () {
    setUp(() => captures.hear([captureOf('a')]));

    test('left out, can wait again; the undo leaves it out', () {
      expect(captures.canAskAgain('a'), isFalse);
      expect(captures.askAgain('a'), isNull);
      captures.ignore(['a']);
      expect(captures.canAskAgain('a'), isTrue);
      final undo = captures.askAgain('a')!;
      expect(of('a').state, CaptureState.waiting);
      undo();
      expect(of('a').state, CaptureState.ignored);
      expect(captures.canAskAgain('無'), isFalse);
    });

    test('cannot while its entry is in the book or the trash', () {
      captures.book([entryFor(of('a'))]);
      expect(captures.canAskAgain('a'), isFalse);
      ledger.entryCommands.remove('capture-a');
      expect(ledger.trash.all, hasLength(1));
      expect(captures.canAskAgain('a'), isFalse);
      ledger.entryCommands.discardTrashed(ledger.trash.all.toList());
      expect(captures.canAskAgain('a'), isTrue);
    });
  });

  test('one that could not be read is kept with its message', () {
    captures.hear([captureOf('a', amount: 0, text: '原文')]);
    expect(of('a').text, '原文');
    captures.ignore(['a']);
    expect(of('a').text, '原文');
  });

  test('each change tells those who watch the captures', () {
    var told = 0;
    ledger.watch(const {Topic.captures}).addListener(() => told++);
    captures.hear([captureOf('a')]);
    captures.ignore(['a'])!();
    captures.hear([captureOf('a')]);
    expect(told, 3);
  });
}
