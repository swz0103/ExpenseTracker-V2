import 'dart:math';

import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart';
import 'package:test/test.dart';

DateTime _on(int day) => DateTime.utc(2026, 10, day);

/// A sum paid for 小明 (positive) or paid back by them (negative).
Entry _moved(
  String id,
  int day,
  int amount, {
  List<String> settles = const [],
}) => Entry(
  id: id,
  date: _on(day),
  type: EntryType.transfer,
  amount: amount.abs(),
  account: amount > 0 ? 'bank' : 'p',
  to: amount > 0 ? 'p' : 'bank',
  category: transferCategory,
  settles: settles,
);

List<(String, int)> _owed(List<Entry> moves, {int opening = 0}) => [
  for (final (e, left) in owedSums(
    'p',
    opening: opening,
    moves: moves,
    change: (e) => e.to == 'p' ? e.amount : -e.amount,
    today: _on(20),
  ))
    (e.id, left),
];

void main() {
  test('a payback goes to the oldest sum first; what is listed is the newest '
      'first', () {
    expect(
      _owed([
        _moved('a', 1, 300),
        _moved('b', 2, 200),
        _moved('back', 3, -350),
        _moved('c', 4, 80),
      ]),
      // 350 clears the 300 and 50 of the 200.
      [('c', 80), ('b', 150)],
    );
    expect(_owed([_moved('a', 1, 300), _moved('back', 2, -300)]), isEmpty);
  });

  test('a payback ticked against a sum goes there first, the rest to the '
      'oldest', () {
    expect(
      _owed([
        _moved('a', 1, 300),
        _moved('b', 2, 200),
        _moved('back', 3, -250, settles: ['b']),
      ]),
      // 200 off b, the 50 over off a.
      [('a', 250)],
    );
    // What it was ticked against is gone: all of it to the oldest.
    expect(
      _owed([
        _moved('a', 1, 300),
        _moved('back', 3, -250, settles: ['gone']),
      ]),
      [('a', 50)],
    );
  });

  test('what is paid ahead waits for the sums paid later', () {
    expect(
      _owed([
        _moved('a', 1, 100),
        _moved('back', 2, -150),
        _moved('b', 3, 30),
        _moved('c', 4, 80),
      ]),
      // 50 ahead: 30 clears b, 20 off c.
      [('c', 60)],
    );
    // Paid ahead from the start.
    expect(_owed([_moved('a', 1, 100)], opening: -40), [('a', 60)]);
  });

  test('what was owed from the start is the oldest sum, listed last', () {
    final moves = [
      _moved('a', 1, 100),
      _moved('back', 2, -250),
      _moved('b', 3, 30),
    ];
    expect(_owed(moves, opening: 400), [
      ('b', 30),
      ('a', 100),
      ('opening:p', 150),
    ]);
    // Ticked against the opening, however books wrote it, past what it
    // was: the rest goes to the oldest left.
    for (final opening in [TransferDrafts.openingSettled, 'opening:p']) {
      expect(
        _owed([
          _moved('a', 1, 100),
          _moved('back', 2, -90, settles: ['a', opening]),
        ], opening: 60),
        [('a', 10), ('opening:p', 60)],
      );
      expect(
        _owed([
          _moved('a', 1, 100),
          _moved('back', 2, -90, settles: [opening]),
        ], opening: 60),
        [('a', 70)],
      );
    }
  });

  test('the row of what was owed from the start is dated by the first move, '
      'or today', () {
    List<(Entry, int)> owed(List<Entry> moves) => owedSums(
      'p',
      opening: 40,
      moves: moves,
      change: (e) => e.amount,
      today: _on(20),
    );
    expect(owed(const []).single.$1.date, _on(20));
    expect(owed([_moved('a', 5, 10)]).last.$1.date, _on(5));
  });

  test('what is listed adds up to the balance whenever it is owed', () {
    final random = Random(7);
    for (var book = 0; book < 400; book++) {
      final opening = random.nextInt(300) - 100;
      final moves = <Entry>[];
      for (var i = 0; i < 12; i++) {
        final amount = 1 + random.nextInt(200);
        moves.add(
          _moved(
            'm$i',
            1 + i,
            random.nextBool() ? amount : -amount,
            settles: [if (i > 0) 'm${random.nextInt(i)}'],
          ),
        );
      }
      final balance = moves.fold(
        opening,
        (sum, e) => sum + (e.to == 'p' ? e.amount : -e.amount),
      );
      final listed = _owed(moves, opening: opening);
      expect(listed.every((o) => o.$2 > 0), isTrue, reason: 'book $book');
      expect(
        listed.fold(0, (sum, o) => sum + o.$2),
        max(0, balance),
        reason: 'book $book',
      );
    }
  });
}
