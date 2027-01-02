import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:expense_tracker/src/core/ledger/persistence/market_rows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart' show StoredRow;

void main() {
  // Kept whole from 400 days before 2026-11-25: 2025-10-21.
  final today = BusinessDate(2026, 11, 25);
  StoredRow day(String on, String body) =>
      StoredRow(0, marketShelf, 'day:$on', body);

  group('foldedMarket', () {
    test('a month already one row on its first day is not read', () {
      final errors = <Object>[];
      // March 2025 is folded already; its row cannot even be read, so
      // reading it would be told.
      final folded = foldedMarket(
        [day('2025-03-01', 'not json')],
        today,
        report: (error, _) => errors.add(error),
      );
      expect(folded.changes, isEmpty);
      expect(folded.from, isEmpty);
      expect(errors, isEmpty);
    });

    test('the rows of a month folded are what it was worked out from', () {
      final folded = foldedMarket([
        day('2025-03-03', '{"rates":{"USD":30.1}}'),
        day('2025-03-04', '{"rates":{"USD":30.2}}'),
        day('2026-11-24', '{"rates":{"USD":32.0}}'),
      ], today);
      expect(folded.from, {
        'day:2025-03-03': '{"rates":{"USD":30.1}}',
        'day:2025-03-04': '{"rates":{"USD":30.2}}',
      });
      expect(folded.changes, hasLength(3));
    });
  });

  test('a close kept of an ETF quoted in a foreign currency is not read: it '
      'was taken for NT\$', () {
    final market = readMarket([
      const StoredRow(
        0,
        marketShelf,
        'quotes',
        '{"prices":{"00668K":18.28,"2330":1000},'
            '"moves":{"00668K":0.1,"2330":5},'
            '"names":{"00668K":"國泰美國道瓊+U"},'
            '"days":{"00668K":"2026-11-24T00:00:00.000Z",'
            '"2330":"2026-11-24T00:00:00.000Z"},'
            '"on":"2026-11-24T00:00:00.000Z",'
            '"doubted":{"00668K":40},'
            '"doubtedOn":{"00668K":"2026-11-24T00:00:00.000Z"}}',
      ),
      day('2026-11-23', '{"closes":{"00668K":18.2,"2330":995}}'),
    ]);
    expect(market.prices, {'2330': 1000});
    expect(market.moves, {'2330': 5});
    expect(market.days.keys, ['2330']);
    expect(market.doubtedCloses, isEmpty);
    expect(
      market.history.closes.exactly('00668K', BusinessDate(2026, 11, 23)),
      isNull,
    );
    expect(
      market.history.closes.exactly('2330', BusinessDate(2026, 11, 23)),
      995,
    );
    expect([for (final h in holdingsOf(market)) h.code], ['2330']);
  });

  test('a price in NT\$ typed for one stands, under its name', () {
    final market = readMarket(const [
      StoredRow(
        0,
        marketShelf,
        'quotes',
        '{"prices":{"00668K":18.28},"names":{"00668K":"國泰美國道瓊+U"},'
            '"days":{"00668K":"2026-11-24T00:00:00.000Z"}}',
      ),
      StoredRow(
        0,
        typedShelf,
        typedRow,
        '{"prices":{"00668K":600},"on":{"00668K":"2026-11-20"}}',
      ),
    ]);
    final held = holdingsOf(market).single;
    expect((held.price, held.name), (600, '國泰美國道瓊+U'));
    expect(typedCodesOf(market), {'00668K'});
  });

  group('foldStillApplies', () {
    final from = {
      'day:2025-03-03': '{"rates":{"USD":30.1}}',
      'day:2025-03-04': '{"rates":{"USD":30.2}}',
    };
    final kept = [
      day('2025-03-03', '{"rates":{"USD":30.1}}'),
      day('2025-03-04', '{"rates":{"USD":30.2}}'),
      // Another month's row, and the latest board: not weighed.
      day('2026-11-24', '{"rates":{"USD":32.0}}'),
      StoredRow(0, marketShelf, 'board', '{}'),
    ];

    test('applies to the rows it was worked out from', () {
      expect(foldStillApplies(from, kept), isTrue);
    });

    test('not when a day of the month was added', () {
      expect(
        foldStillApplies(from, [
          ...kept,
          day('2025-03-05', '{"rates":{"USD":30.3}}'),
        ]),
        isFalse,
      );
    });

    test('not when a day of the month was changed', () {
      expect(
        foldStillApplies(from, [
          day('2025-03-03', '{"rates":{"USD":30.1}}'),
          day('2025-03-04', '{"rates":{"USD":31.0}}'),
        ]),
        isFalse,
      );
    });

    test('not when a day of the month was taken away', () {
      expect(foldStillApplies(from, [kept.first]), isFalse);
    });
  });
}
