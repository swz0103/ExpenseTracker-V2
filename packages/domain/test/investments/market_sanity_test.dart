import 'package:domain/investments.dart';
import 'package:test/test.dart';

/// A close or rate more than ten times away from the last one kept
/// is doubted.
void main() {
  /// A figure doubted on 12/14, and the two days it may be looked at on.
  DoubtedFigure doubted(double figure) =>
      (figure: figure, day: DateTime.utc(2026, 12, 14));
  final sameDay = DateTime.utc(2026, 12, 14);
  final nextDay = DateTime.utc(2026, 12, 15);

  test('within ten times either way is taken', () {
    expect(doubtfulMoveFactor, 10);
    // 1,000 × 10 = 10,000 and 1,000 ÷ 10 = 100: the edges are taken.
    expect(doubtfulMove(kept: 1000, fetched: 10000), isFalse);
    expect(doubtfulMove(kept: 1000, fetched: 100), isFalse);
    // A split of one for four: 200 to 50.
    expect(doubtfulMove(kept: 200, fetched: 50), isFalse);
    expect(doubtfulMove(kept: 31.5, fetched: 32.1), isFalse);
  });

  test('further away is doubted', () {
    expect(doubtfulMove(kept: 1000, fetched: 10000.5), isTrue);
    expect(doubtfulMove(kept: 1000, fetched: 99.9), isTrue);
    // A rate of 99,999,999,999 or 0.00001 against 31.5.
    expect(doubtfulMove(kept: 31.5, fetched: 99999999999), isTrue);
    expect(doubtfulMove(kept: 31.5, fetched: 0.00001), isTrue);
  });

  test('a price under one is a price', () {
    // 0.5 to 50 is a hundred times; 0.5 to 0.9 is not twice.
    expect(doubtfulMove(kept: 0.5, fetched: 50), isTrue);
    expect(takesFetched(kept: 0.5, fetched: 0.9), isTrue);
  });

  test('a figure that is no price is doubted, kept or not', () {
    for (final fetched in [0.0, -5.0, double.nan, double.infinity]) {
      expect(doubtfulMove(kept: 10, fetched: fetched), isTrue);
      expect(doubtfulMove(kept: null, fetched: fetched), isTrue);
    }
  });

  test('with nothing sound kept, a positive figure is taken', () {
    expect(doubtfulMove(kept: null, fetched: 99999), isFalse);
    expect(doubtfulMove(kept: 0, fetched: 5), isFalse);
    expect(doubtfulMove(kept: double.nan, fetched: 5), isFalse);
  });

  group('a doubted move is taken when there is reason to', () {
    test('a split of one for twenty the book holds is taken at once', () {
      // 1,000 to 50 is twenty times smaller: doubted alone.
      expect(takesFetched(kept: 1000, fetched: 50), isFalse);
      // Shares x 20: 1,000 / 20 = 50 expected, 50 taken.
      expect(takesFetched(kept: 1000, fetched: 50, reshapedBy: 20), isTrue);
      // A capital reduction of half: shares x 0.5, 1,000 / 0.5 = 2,000;
      // 15,000 is 7.5 times that, within ten.
      expect(takesFetched(kept: 1000, fetched: 15000, reshapedBy: 0.5), isTrue);
    });

    test('a garbled close after a split is still doubted', () {
      // 1:20, expected 1,000 / 20 = 50; a close garbled 100 times, 5,000,
      // is 5,000 / 50 = 100 times that: past ten, doubted, though only
      // five times the close kept before the split.
      expect(takesFetched(kept: 1000, fetched: 5000), isTrue);
      expect(takesFetched(kept: 1000, fetched: 5000, reshapedBy: 20), isFalse);
      // Then the normal rules: fetched again agreeing, or a long gap.
      expect(
        takesFetched(
          kept: 1000,
          fetched: 5000,
          reshapedBy: 20,
          doubtedBefore: doubted(5000),
          on: nextDay,
        ),
        isTrue,
      );
      expect(
        takesFetched(
          kept: 1000,
          fetched: 5000,
          reshapedBy: 20,
          keptDaysAgo: 31,
        ),
        isTrue,
      );
      // A ratio that is no ratio is no reason.
      expect(takesFetched(kept: 1000, fetched: 50, reshapedBy: 0), isFalse);
      expect(
        takesFetched(kept: 1000, fetched: 50, reshapedBy: double.nan),
        isFalse,
      );
      expect(takesFetched(kept: null, fetched: 50, reshapedBy: 20), isTrue);
    });

    test('a split of one for ten then a 5% fall: taken on the second '
        'day', () {
      // 1,000 / 10 = 100, less 5% = 95: 1,000 / 95 = 10.5 times, doubted.
      expect(takesFetched(kept: 1000, fetched: 95, on: sameDay), isFalse);
      bool again(double fetched, DateTime? on) => takesFetched(
        kept: 1000,
        fetched: fetched,
        doubtedBefore: doubted(95),
        on: on,
      );
      // The next day at 96: |96 - 95| = 1 <= 95 x 0.1 = 9.5, agreed; the
      // same figure agrees too.
      expect(again(96, nextDay), isTrue);
      expect(again(95, nextDay), isTrue);
      // One for twenty-two: 1,000 / 22 = 45.45, then 46 the next day.
      expect(
        takesFetched(
          kept: 1000,
          fetched: 46,
          doubtedBefore: doubted(45.45),
          on: nextDay,
        ),
        isTrue,
      );
    });

    test('the same day looked at again is no second figure', () {
      bool again(double fetched, DateTime? on) => takesFetched(
        kept: 1000,
        fetched: fetched,
        doubtedBefore: doubted(10),
        on: on,
      );
      // 1,000 written two places short, in the list read twice.
      expect(again(10, sameDay), isFalse);
      // A figure of a day not known vouches for nothing either.
      expect(again(10, null), isFalse);
      // The sound close of the same day is taken as ever.
      expect(again(1010, sameDay), isTrue);
    });

    test('after a long gap the kept figure gives way', () {
      expect(doubtfulMoveKeptDays, 30);
      expect(takesFetched(kept: 1000, fetched: 20, keptDaysAgo: 30), isFalse);
      expect(takesFetched(kept: 1000, fetched: 20, keptDaysAgo: 31), isTrue);
    });

    test('a garbled figure is still refused', () {
      // 1,000 written two places too long: 100,000, once.
      expect(takesFetched(kept: 1000, fetched: 100000), isFalse);
      // Then the true close, near the kept one: taken as ever.
      expect(
        takesFetched(
          kept: 1000,
          fetched: 1010,
          doubtedBefore: doubted(100000),
          on: nextDay,
        ),
        isTrue,
      );
      // Two garbled figures that disagree: 100,000 then 1,000,000 is
      // |1,000,000 - 100,000| = 900,000 > 100,000 x 0.1 = 10,000.
      expect(agreeingFetchesBand, 0.1);
      expect(
        takesFetched(
          kept: 1000,
          fetched: 1000000,
          doubtedBefore: doubted(100000),
          on: nextDay,
        ),
        isFalse,
      );
      // No price is taken whatever the reason.
      expect(
        takesFetched(
          kept: 1000,
          fetched: double.nan,
          keptDaysAgo: 99,
          reshapedBy: 1,
        ),
        isFalse,
      );
      expect(
        takesFetched(
          kept: 1000,
          fetched: 20,
          doubtedBefore: doubted(double.nan),
          on: nextDay,
        ),
        isFalse,
      );
    });
  });

  test('a doubt more than thirty days older than the fetch is let go of', () {
    final doubts = <String, DoubtedFigure>{
      // 10/31 to 11/30 is 30 days: still standing.
      'USD': (figure: 400, day: DateTime.utc(2026, 10, 31)),
      // 10/30 to 11/30 is 31 days: let go of.
      'JPY': (figure: 2, day: DateTime.utc(2026, 10, 30)),
    };
    expect(doubtsStanding(doubts, DateTime.utc(2026, 11, 30)), {
      'USD': (figure: 400.0, day: DateTime.utc(2026, 10, 31)),
    });
  });
}
