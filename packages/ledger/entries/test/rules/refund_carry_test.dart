import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart';
import 'package:test/test.dart';

final _day = DateTime.utc(2026, 10, 4);

Entry _buy({
  int amount = 100,
  String account = 'card',
  String category = '飲食',
  List<(String, int)> parts = const [('飲食', 60), ('交通', 40)],
  List<String> tags = const ['a'],
  int? home,
}) => Entry(
  id: 'p',
  date: _day,
  type: EntryType.expense,
  amount: amount,
  account: account,
  category: parts.isEmpty ? category : parts.first.$1,
  parts: parts,
  tags: tags,
  home: home,
);

Entry _refund(
  String id,
  int amount, {
  String account = 'card',
  String category = '飲食',
  List<(String, int)> parts = const [],
  int? home,
}) => Entry(
  id: id,
  date: _day,
  type: EntryType.income,
  amount: amount,
  account: account,
  category: category,
  parts: parts,
  tags: const ['a'],
  home: home,
  refundOf: 'p',
  note: 'kept',
);

List<Entry> _changed(RefundCarry carry) => switch (carry) {
  RefundsCarried(:final changed) => changed,
  RefundsRefused(:final issue) => fail('refused: $issue'),
};

void main() {
  final split80 = _refund('r', 80, parts: const [('飲食', 48), ('交通', 32)]);

  group('refused, nothing carried (review 61)', () {
    RecordIssue? refused(RefundCarry carry) => switch (carry) {
      RefundsRefused(:final issue) => issue,
      RefundsCarried() => null,
    };

    test('a move to another currency (D133)', () {
      final carry = carryRefunds(
        _buy(),
        _buy(account: 'usd', home: 3200),
        [split80],
        toCard: false,
        sameCurrency: false,
      );
      expect(refused(carry), isA<RefundedOtherCurrency>());
    });

    test('a move within the currency still carries', () {
      final carry = carryRefunds(_buy(), _buy(account: 'bank'), [
        split80,
      ], toCard: false);
      expect(_changed(carry).single.account, 'bank');
    });

    test('a day after a refund', () {
      final later = Entry(
        id: 'p',
        date: _day.add(const Duration(days: 1)),
        type: EntryType.expense,
        amount: 100,
        account: 'card',
        category: '飲食',
        parts: const [('飲食', 60), ('交通', 40)],
        tags: const ['a'],
      );
      expect(
        refused(carryRefunds(_buy(), later, [split80], toCard: true)),
        isA<RefundedBeforeSpending>(),
      );
      // The refund's own day is fine.
      expect(
        refused(carryRefunds(_buy(), _buy(), [split80], toCard: true)),
        isNull,
      );
    });

    test(
      'a purchase already past a refund can still be edited (review 63)',
      () {
        final past = Entry(
          id: 'p',
          date: _day.add(const Duration(days: 1)),
          type: EntryType.expense,
          amount: 100,
          account: 'card',
          category: '飲食',
          parts: const [('飲食', 60), ('交通', 40)],
          tags: const ['a'],
        );
        // Its day left where it was: a note-only edit is not refused.
        expect(
          refused(carryRefunds(past, past, [split80], toCard: true)),
          isNull,
        );
        // Moved later still is.
        final later = Entry(
          id: 'p',
          date: _day.add(const Duration(days: 2)),
          type: EntryType.expense,
          amount: 100,
          account: 'card',
          category: '飲食',
          parts: const [('飲食', 60), ('交通', 40)],
          tags: const ['a'],
        );
        expect(
          refused(carryRefunds(past, later, [split80], toCard: true)),
          isA<RefundedBeforeSpending>(),
        );
      },
    );
  });

  test('no refunds: nothing to carry', () {
    expect(
      _changed(carryRefunds(_buy(), _buy(amount: 1), [], toCard: true)),
      isEmpty,
    );
  });

  test('a change that touches nothing they give back leaves them', () {
    expect(
      _changed(carryRefunds(_buy(), _buy(), [split80], toCard: true)),
      isEmpty,
    );
  });

  test('an amount below what was given back is refused', () {
    final carry = carryRefunds(_buy(), _buy(amount: 50, parts: const []), [
      split80,
    ], toCard: true);
    expect(carry, isA<RefundsRefused>());
    // 80 given back.
    expect(
      ((carry as RefundsRefused).issue as RefundedBeyondAmount).refunded,
      80,
    );
  });

  test('the amount down to what was given back is kept', () {
    final changed = _changed(
      carryRefunds(_buy(parts: const []), _buy(amount: 80, parts: const []), [
        _refund('r', 80),
      ], toCard: true),
    );
    expect(changed, isEmpty);
  });

  test('a split part below what was given back under it is refused', () {
    final carry = carryRefunds(
      _buy(),
      _buy(parts: const [('飲食', 20), ('交通', 80)]),
      [split80],
      toCard: true,
    );
    // 飲食 had 48 given back; 20 is less.
    expect(
      ((carry as RefundsRefused).issue as RefundedBeyondPart).category,
      '飲食',
    );
  });

  test('a split part taken away that had refunds is refused', () {
    final carry = carryRefunds(
      _buy(),
      _buy(parts: const [('飲食', 60), ('住', 40)]),
      [split80],
      toCard: true,
    );
    expect(
      ((carry as RefundsRefused).issue as RefundedBeyondPart).category,
      '交通',
    );
  });

  test('a split moved within what is left keeps the refund parts', () {
    final changed = _changed(
      carryRefunds(_buy(), _buy(parts: const [('飲食', 50), ('交通', 50)]), [
        split80,
      ], toCard: true),
    );
    expect(changed, isEmpty);
  });

  test('the category of a spending not split goes to its refunds', () {
    final changed = _changed(
      carryRefunds(
        _buy(parts: const []),
        _buy(category: '交通', parts: const []),
        [_refund('r', 80)],
        toCard: true,
      ),
    );
    expect(changed.single.category, '交通');
    expect(changed.single.parts, isEmpty);
    expect(changed.single.note, 'kept');
    expect(changed.single.amount, 80);
  });

  test('a split taken away puts the refunds under the one category', () {
    final changed = _changed(
      carryRefunds(_buy(), _buy(category: '交通', parts: const []), [
        split80,
      ], toCard: true),
    );
    expect(changed.single.category, '交通');
    expect(changed.single.parts, isEmpty);
  });

  test('a split made shares the refunds over it', () {
    final changed = _changed(
      carryRefunds(_buy(parts: const []), _buy(), [
        _refund('r', 80),
      ], toCard: true),
    );
    // 80 over 60/40: 48/32.
    expect(changed.single.parts, [('飲食', 48), ('交通', 32)]);
    expect(changed.single.category, '飲食');
  });

  test('tags go with the spending', () {
    final changed = _changed(
      carryRefunds(_buy(), _buy(tags: const ['b', 'c']), [
        split80,
      ], toCard: true),
    );
    expect(changed.single.tags, ['b', 'c']);
  });

  test('the account goes to refunds that went back where it was paid', () {
    final changed = _changed(
      carryRefunds(_buy(account: 'bank'), _buy(account: 'bank2'), [
        _refund('r1', 10, account: 'bank'),
        _refund('r2', 10, account: 'bank3'),
      ], toCard: false),
    );
    expect([for (final r in changed) (r.id, r.account)], [('r1', 'bank2')]);
  });

  test('every refund goes to a card the spending moved to', () {
    final changed = _changed(
      carryRefunds(
        _buy(account: 'bank', parts: const []),
        _buy(account: 'card', parts: const []),
        [_refund('r2', 10, account: 'bank3')],
        toCard: true,
      ),
    );
    expect(changed.single.account, 'card');
  });

  test('a foreign spending worth more at home shares it again', () {
    final changed = _changed(
      carryRefunds(
        _buy(parts: const [], home: 3200),
        _buy(parts: const [], home: 3300),
        [_refund('r1', 30, home: 960), _refund('r2', 70, home: 2240)],
        toCard: true,
      ),
    );
    // 3300 × 30 / 100 = 990; the last gives back the rest, 3300 − 990.
    expect([for (final r in changed) r.home], [990, 2310]);
  });

  test('a foreign spending of a new amount shares its worth again', () {
    final changed = _changed(
      carryRefunds(
        _buy(parts: const [], home: 3200),
        _buy(amount: 200, parts: const [], home: 6400),
        [_refund('r1', 50, home: 1600)],
        toCard: true,
      ),
    );
    // 6400 × 50 / 200 = 1600: the same worth, nothing to change.
    expect(changed, isEmpty);
  });

  test('worth at home kept when neither it nor the amount changed', () {
    final changed = _changed(
      carryRefunds(
        _buy(parts: const [], home: 3200),
        _buy(parts: const [], home: 3200, tags: const ['z']),
        [_refund('r1', 30, home: 1000)],
        toCard: true,
      ),
    );
    expect(changed.single.home, 1000);
  });

  test('a spending no longer foreign leaves no worth at home', () {
    final changed = _changed(
      carryRefunds(_buy(parts: const [], home: 3200), _buy(parts: const []), [
        _refund('r1', 30, home: 960),
      ], toCard: true),
    );
    expect(changed.single.home, isNull);
  });

  test('withShare keeps everything else of the refund', () {
    final r = _refund('r', 5);
    final next = r.withShare(
      account: 'x',
      category: 'c',
      parts: const [('c', 3), ('d', 2)],
      tags: const ['t'],
      home: 9,
    );
    expect(
      (next.id, next.amount, next.refundOf, next.note, next.type, next.date),
      (r.id, r.amount, r.refundOf, r.note, r.type, r.date),
    );
    expect((next.account, next.category, next.home), ('x', 'c', 9));
    expect(next.parts, [('c', 3), ('d', 2)]);
    expect(next.tags, ['t']);
  });
}
