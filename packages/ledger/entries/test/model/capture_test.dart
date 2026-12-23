import 'package:ledger_entries/model/capture.dart';
import 'package:test/test.dart';

void main() {
  Capture of(
    String id, {
    int amount = 75,
    int minute = 0,
    String? lastFour = '1234',
    String from = 'bank',
    String merchant = '',
  }) => Capture(
    id: id,
    amount: amount,
    at: DateTime.utc(2026, 12, 20, 16, minute),
    merchant: merchant,
    lastFour: lastFour,
    sources: [CaptureSource(id, from)],
  );

  group('the same purchase', () {
    final bank = of('a');

    test('is the same amount on the same card within ten minutes, told by '
        'another', () {
      expect(bank.sameAs(of('b', from: 'wallet', minute: 10)), isTrue);
      expect(of('b', from: 'wallet', minute: 10).sameAs(bank), isTrue);
    });

    test('is not one of another amount, card or time', () {
      expect(bank.sameAs(of('b', from: 'wallet', amount: 76)), isFalse);
      expect(bank.sameAs(of('b', from: 'wallet', lastFour: '9')), isFalse);
      expect(bank.sameAs(of('b', from: 'wallet', minute: 11)), isFalse);
    });

    test('is not told by the same reader twice: two rides are two', () {
      expect(bank.sameAs(of('b', minute: 1)), isFalse);
    });

    test('is not told with no card to go by', () {
      final none = of('a', lastFour: null);
      expect(none.sameAs(of('b', from: 'wallet', lastFour: null)), isFalse);
    });
  });

  test('heard of again, it lists where, each message once, and keeps the '
      'shop it knew', () {
    final more = of('a').heardFrom(const [
      CaptureSource('a', 'bank'),
      CaptureSource('b', 'wallet'),
    ], merchant: '早餐店');
    expect(more.sources, const [
      CaptureSource('a', 'bank'),
      CaptureSource('b', 'wallet'),
    ]);
    expect(more.merchant, '早餐店');
    expect(more.heardFrom(const [], merchant: '別家').merchant, '早餐店');
    expect((more.id, more.amount, more.lastFour), ('a', 75, '1234'));
  });

  test('a change of state keeps the rest, and the entry it is booked as', () {
    final booked = of('a', merchant: '早餐店').inState(CaptureState.booked);
    expect(booked.state, CaptureState.booked);
    expect((booked.merchant, booked.sources.length), ('早餐店', 1));
    expect(booked.entryId, 'capture-a');
    expect(of('a').entryId, booked.entryId);
  });

  test('a source is known by its message and its reader', () {
    const source = CaptureSource('a', 'bank');
    expect(source, const CaptureSource('a', 'bank'));
    expect(source.hashCode, const CaptureSource('a', 'bank').hashCode);
    expect(source, isNot(const CaptureSource('a', 'wallet')));
    expect(source, isNot(const CaptureSource('b', 'bank')));
    expect('$source', 'CaptureSource(a, bank)');
  });
}
