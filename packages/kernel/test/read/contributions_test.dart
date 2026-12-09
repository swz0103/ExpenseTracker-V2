import 'package:kernel/kernel.dart';
import 'package:test/test.dart';

const words = ContributionPoint<String>('words');
const numbers = ContributionPoint<int>('numbers');
const keyed = ContributionPoint<String>(
  'keyed',
  keyOf: _self,
  orderOf: _length,
);

Object? _self(String s) => s;
int _length(String s) => s.length;

void main() {
  test('what owners add, in order, with who added it', () {
    final c = Contributions();
    c.on(words)
      ..add(const OwnerId('a'), 'one')
      ..add(const OwnerId('b'), 'two');
    c.on(numbers).add(const OwnerId('a'), 3);
    expect(c.of(words), ['one', 'two']);
    expect(c.owned(words), [
      (const OwnerId('a'), 'one'),
      (const OwnerId('b'), 'two'),
    ]);
    expect(c.of(numbers), [3]);
    expect(c.of(valuers), isEmpty);
    expect(c.owned(valuers), isEmpty);
    expect(words.name, 'words');
  });

  test('a keyed point refuses a second item with the same key', () {
    final c = Contributions();
    c.on(keyed).add(const OwnerId('a'), 'one');
    expect(
      () => c.on(keyed).add(const OwnerId('b'), 'one'),
      throwsA(
        isA<DuplicateContribution>()
            .having((e) => e.first, 'first', const OwnerId('a'))
            .having((e) => e.second, 'second', const OwnerId('b'))
            .having((e) => '$e', 'words', contains('"one" to keyed')),
      ),
    );
    expect(c.of(keyed), ['one']);
    // A point without keys takes the same item twice.
    c.on(words)
      ..add(const OwnerId('a'), 'x')
      ..add(const OwnerId('a'), 'x');
    expect(c.of(words), ['x', 'x']);
  });

  test('sorted: by order, then by owner, then as added', () {
    final c = Contributions();
    c.on(keyed)
      ..add(const OwnerId('b'), 'ccc')
      ..add(const OwnerId('b'), 'bb')
      ..add(const OwnerId('a'), 'aa')
      ..add(const OwnerId('a'), 'd');
    // Lengths 3, 2, 2, 1: d first; of the two of 2, owner a before b.
    expect(c.sorted(keyed), ['d', 'aa', 'bb', 'ccc']);
    // Installed the other way round, the same order.
    final swapped = Contributions();
    swapped.on(keyed)
      ..add(const OwnerId('a'), 'd')
      ..add(const OwnerId('a'), 'aa')
      ..add(const OwnerId('b'), 'bb')
      ..add(const OwnerId('b'), 'ccc');
    expect(swapped.sorted(keyed), ['d', 'aa', 'bb', 'ccc']);
    // Without an order, as added.
    c.on(words)
      ..add(const OwnerId('b'), 'z')
      ..add(const OwnerId('a'), 'y');
    expect(c.sorted(words), ['z', 'y']);
  });

  test('a module host: without a reader or valuer, no setting', () {
    const host = ModuleHost();
    expect(host.valuer, isNull);
    expect(host.reader, isNull);
    expect(host.setting('loans.rate'), isNull);
    int? one(String unit, BigInt amount, Day asOf) => 1;
    final valued = ModuleHost(valuer: one, setting: (key) => '$key!');
    expect(valued.valuer!('USD', BigInt.one, Day.stored(20261125)), 1);
    expect(valued.setting('a'), 'a!');
  });
}
