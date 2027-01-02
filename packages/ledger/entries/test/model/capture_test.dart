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
    String? kind,
  }) => Capture(
    id: id,
    amount: amount,
    at: DateTime.utc(2026, 12, 20, 16, minute),
    merchant: merchant,
    lastFour: lastFour,
    kind: kind,
    sources: [CaptureSource(id, from)],
  );

  // The first pays from a phone under a number of its own.
  const cards = CardDigits([
    ['1234', '5678'],
    ['9012'],
    [],
  ]);

  group('the same purchase', () {
    final bank = of('a');

    test('is the same amount on the same card within ten minutes, told by '
        'another', () {
      final other = of('b', from: 'wallet', minute: 10);
      expect(bank.sameAs(other, cards), isTrue);
      expect(other.sameAs(bank, cards), isTrue);
    });

    test('is one card under a number of its own on the phone', () {
      final phone = of('b', from: 'wallet', lastFour: '5678');
      expect(bank.sameAs(phone, cards), isTrue);
      expect(phone.sameAs(bank, cards), isTrue);
      expect(bank.sameAs(phone, const CardDigits([])), isFalse);
    });

    test('is not one of another amount, card or time', () {
      expect(bank.sameAs(of('b', from: 'wallet', amount: 76), cards), isFalse);
      expect(
        bank.sameAs(of('b', from: 'wallet', lastFour: '9'), cards),
        isFalse,
      );
      expect(bank.sameAs(of('b', from: 'wallet', minute: 11), cards), isFalse);
    });

    test('is not told by the same reader twice: two rides are two', () {
      expect(bank.sameAs(of('b', minute: 1), cards), isFalse);
    });

    test('is not told with no card to go by', () {
      final none = of('a', lastFour: null);
      final other = of('b', from: 'wallet', lastFour: null);
      expect(none.sameAs(other, cards), isFalse);
      expect(none.sameAs(of('b', from: 'wallet'), cards), isFalse);
    });
  });

  test('told of by what may not be from who it says, it is until another '
      'that is tells of it', () {
    final none = of('a').asUnverified();
    expect((of('a').unverified, none.unverified), (false, true));
    final other = of('b', from: 'wallet');
    expect(none.heardAs(other).unverified, isFalse);
    expect(other.heardAs(none).unverified, isFalse);
    expect(none.heardAs(other.asUnverified()).unverified, isTrue);
    expect(none.inState(CaptureState.ignored).unverified, isTrue);
  });

  test('digits can name one card when it is named by both, or by one the '
      'book does not know', () {
    for (final (a, b, one, may) in [
      ('1234', '1234', true, true),
      ('1234', '5678', true, true),
      ('1234', '9012', false, false),
      ('1234', '9999', false, true),
      ('9999', '9999', true, true),
    ]) {
      expect(cards.one(a, b), one, reason: '$a $b');
      expect(cards.one(b, a), one, reason: '$b $a');
      expect(cards.mayBeOne(a, b), may, reason: '$a $b');
      expect(cards.mayBeOne(b, a), may, reason: '$b $a');
    }
    expect(cards.mayBeOne(null, '1234'), isTrue);
    expect(cards.mayBeOne('1234', null), isTrue);
  });

  test('told by another too, it lists both, each message once, and keeps '
      'what it knew', () {
    final other = of('b', from: 'wallet', merchant: '早餐店', kind: '餐飲');
    final more = of('a').heardAs(other);
    expect(more.sources, const [
      CaptureSource('a', 'bank'),
      CaptureSource('b', 'wallet'),
    ]);
    expect((more.merchant, more.kind), ('早餐店', '餐飲'));
    expect((more.id, more.amount, more.lastFour), ('a', 75, '1234'));

    final again = more.heardAs(of('b', from: 'wallet', merchant: '別家'));
    expect((again.merchant, again.kind), ('早餐店', '餐飲'));
    expect(again.sources, more.sources);
    expect(more.heardAs(of('c', kind: '超市')).kind, '餐飲');
  });

  test('a change of state keeps the rest, and the entry it is booked as', () {
    final booked = of(
      'a',
      merchant: '早餐店',
      kind: '餐飲',
    ).inState(CaptureState.booked);
    expect(booked.state, CaptureState.booked);
    expect((booked.merchant, booked.kind), ('早餐店', '餐飲'));
    expect(booked.sources, hasLength(1));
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

  group('a trade', () {
    Capture trade({
      bool sell = false,
      String? code,
      int fee = 20,
      int tax = 0,
    }) => Capture.traded(
      id: 't',
      at: DateTime.utc(2026, 12, 18),
      trade: CaptureTrade(
        sell: sell,
        name: '台灣範例',
        code: code,
        shares: 1000,
        amount: 50000,
        fee: fee,
        tax: tax,
      ),
      text: '買進 台灣範例',
      sources: const [CaptureSource('t', 'statement')],
    );

    test('has words and no amount of its own, and is what it was however it '
        'is kept', () {
      final one = trade();
      expect((one.amount, one.text, one.merchant), (0, '買進 台灣範例', ''));
      for (final now in [
        one.inState(CaptureState.ignored),
        one.asUnverified(),
        one.heardAs(of('b', merchant: '早餐店', kind: '餐飲')),
      ]) {
        expect(now.trade, same(one.trade));
        expect((now.amount, now.text), (0, '買進 台灣範例'));
      }
      expect(one.inState(CaptureState.booked).state, CaptureState.booked);
      expect(one.asUnverified().unverified, isTrue);
    });

    test('is paid with its fee, and a sale got less its fee and tax', () {
      expect(trade().trade!.paid, 50020);
      expect(trade(sell: true, tax: 150).trade!.paid, 49830);
    });

    test('is the same as one of the same figures, by its code where it has '
        'one', () {
      expect(trade().trade!.key, trade().trade!.key);
      expect(trade().trade!.key, isNot(trade(sell: true).trade!.key));
      expect(trade().trade!.key, isNot(trade(fee: 21).trade!.key));
      expect(trade(code: '9901').trade!.key, isNot(trade().trade!.key));
    });
  });
}
