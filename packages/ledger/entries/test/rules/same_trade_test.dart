import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart';
import 'package:test/test.dart';

void main() {
  final day = DateTime.utc(2026, 12, 18);

  Entry of({
    EntryType type = EntryType.buy,
    DateTime? on,
    int shares = 1000,
    int amount = 50000,
    EntryMark? mark,
  }) => Entry(
    id: 'e',
    date: on ?? day,
    type: type,
    amount: amount,
    account: 'bank',
    category: investmentCategory,
    holding: '9901',
    shares: shares,
    mark: mark,
  );

  bool told(Entry e, {bool sell = false}) =>
      isTradeTold(e, sell: sell, day: day, shares: 1000, amount: 50000);

  test(
    'a trade of that way, day and shares, for nearly that amount, is it',
    () {
      expect(told(of()), isTrue);
      expect(told(of(amount: 50500)), isTrue);
      expect(told(of(amount: 49500)), isTrue);
      expect(told(of(amount: 50501)), isFalse);
      expect(told(of(type: EntryType.sell)), isFalse);
      expect(told(of(type: EntryType.sell), sell: true), isTrue);
      expect(told(of(on: DateTime.utc(2026, 12, 17))), isFalse);
      expect(told(of(shares: 999)), isFalse);
    },
  );

  test('one of a small amount may be a dollar off', () {
    bool small(int amount) => isTradeTold(
      of(amount: amount, shares: 1),
      sell: false,
      day: day,
      shares: 1,
      amount: 20,
    );
    expect([small(21), small(19), small(22)], [true, true, false]);
  });

  test('one whose day was not remembered is told by the rest', () {
    final undated = of(on: DateTime.utc(2020), mark: EntryMark.undated);
    expect(told(undated), isTrue);
    expect(told(of(on: DateTime.utc(2020))), isFalse);
  });
}
