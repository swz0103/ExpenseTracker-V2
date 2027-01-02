import 'package:domain/investments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/past_drafts.dart';
import 'package:ledger_investments/src/calc/unsaid_split.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart';

void main() {
  DateTime on(int month, int day) => DateTime.utc(2025, month, day);

  // 500 to 530 a share, then one became four on 8/25.
  final closes = PriceLine([
    (on(8, 11), 500),
    (on(8, 12), 520),
    (on(8, 13), 530),
    (on(8, 25), 136.5),
    (on(8, 26), 140),
  ]);

  UnsaidSplit? asked(List<Entry> trades) =>
      unsaidSplit(closes, splitAdjusted(closes).splits, trades);

  Entry buy(DateTime day, int price, {int shares = 1000}) => trade(
    'b$day',
    EntryType.buy,
    day,
    price * shares,
    code: '2327',
    shares: shares,
  );

  test('a buy at what a share cost before it is asked about', () {
    expect(asked([buy(on(8, 12), 515)]), (
      day: on(8, 25),
      into: 4,
      past: false,
    ));
    // All the shares from before it are 過往投資.
    final before = past('p', code: '2327', amount: 515000, day: on(8, 12));
    expect(asked([before])?.past, isTrue);
    expect(asked([before, buy(on(8, 13), 530)])?.past, isFalse);
  });

  test('none for shares already written as what they became', () {
    // 4,000 at 130: the price of a quarter share that day.
    expect(asked([buy(on(8, 12), 130, shares: 4000)]), isNull);
    // Bought since, or on a day of which no close is known.
    expect(asked([buy(on(8, 25), 138)]), isNull);
    expect(asked([buy(on(3, 3), 600)]), isNull);
    // On a day not remembered: its shares are today's.
    final undated = pastTrade(
      id: 'u',
      type: EntryType.buy,
      code: '2327',
      shares: 1000,
      amount: 515000,
      day: null,
      undated: () => on(8, 12),
    );
    expect(asked([undated]), isNull);
  });

  test('none once the book says it, on any day about it', () {
    Entry split(DateTime day) =>
        trade('s$day', EntryType.dividend, day, 0, code: '2327', shares: 3000);
    for (final day in [on(8, 22), on(8, 25), on(9, 30)]) {
      expect(asked([buy(on(8, 12), 515), split(day)]), isNull, reason: '$day');
    }
    // A dividend in shares of another time is not it.
    expect(asked([buy(on(8, 12), 515), split(on(5, 2))]), isNotNull);
  });

  test('none where the prices tell of none', () {
    expect(unsaidSplit(closes, const [], [buy(on(8, 12), 515)]), isNull);
  });
}
