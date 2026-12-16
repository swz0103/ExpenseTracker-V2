import 'package:expense_tracker/src/core/messages/market_messages.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a refresh of closes and rates says of what it did not take.
void main() {
  test('nothing to say when all was taken', () {
    expect(marketProblem(missed: const [], doubted: const []), isNull);
  });

  test('stocks with no close are named', () {
    expect(
      marketProblem(missed: const ['9999', '1234'], doubted: const []),
      '9999、1234 抓不到收盤價',
    );
  });

  test('out of reach, said once: the closes kept stand (review 52 #5)', () {
    expect(
      marketProblem(missed: const [], doubted: const [], offline: true),
      '連不上交易所，先沿用前次的收盤價',
    );
  });

  test('figures doubted are named, the ones before kept (D95)', () {
    expect(
      marketProblem(missed: const [], doubted: const ['2330', 'USD']),
      '2330、USD 的行情與前次相差太大，先沿用前次的數字',
    );
    expect(
      marketProblem(missed: const ['9999'], doubted: const ['2330']),
      '9999 抓不到收盤價；2330 的行情與前次相差太大，先沿用前次的數字',
    );
  });

  // R136-1: the word says the direction, so the share carries no sign; a
  // fall once read 當日跌 +0.8%.
  test("the day's move: its direction in a word, the share unsigned", () {
    expect(marketDayMove(800, 100000), '當日漲 0.8%');
    expect(marketDayMove(-800, 100000), '當日跌 0.8%');
    expect(marketDayMove(0, 100000), '當日 0.0%');
    expect(marketDayMove(-800, 0), '當日跌 0.0%');
  });

  // R136-4: with amounts hidden the line gives no direction.
  test("the day's move with amounts hidden: the share alone", () {
    expect(marketDayMove(800, 100000, hidden: true), '當日 0.8%');
    expect(marketDayMove(-800, 100000, hidden: true), '當日 0.8%');
    expect(marketDayMove(0, 100000, hidden: true), '當日 0.0%');
  });
}
