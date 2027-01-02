import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/core/platform/board_asked.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market_data.dart';
import 'package:storage/storage.dart' show EncryptedDatabase;
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

/// A close as a source has it: the price and the change from the day
/// before.
typedef _Close = (String price, String change);

/// The exchanges as they are at one moment: what day each day list is of,
/// with its closes, and what the quote board shows.
final class _Exchanges implements MarketTransport {
  /// TWSE's day list: its day (ROC, `1151214`) and closes by code.
  (String, Map<String, _Close>) listed = ('1151214', const {});

  /// TPEx's.
  (String, Map<String, _Close>) counter = ('1151214', const {});

  /// The quote board: its day (`20261215`), the last trade and the close
  /// before, by code; null while it refuses.
  (String, Map<String, (String last, String before)>)? board = (
    '20261215',
    const {},
  );

  /// The codes of each request to the board, in order.
  final boardAsked = <List<String>>[];

  static String _list(
    (String, Map<String, _Close>) list,
    String code,
    String close,
  ) => jsonEncode([
    for (final MapEntry(key: stock, value: (price, change)) in list.$2.entries)
      {'Date': list.$1, code: stock, close: price, 'Change': change},
  ]);

  @override
  Future<MarketResponse> get(Uri uri) async {
    if (uri == MarketDataGateway.twseUri) {
      return MarketResponse(200, _list(listed, 'Code', 'ClosingPrice'));
    }
    if (uri == MarketDataGateway.tpexUri) {
      return MarketResponse(
        200,
        _list(counter, 'SecuritiesCompanyCode', 'Close'),
      );
    }
    if (uri.host == MarketDataGateway.misHost) {
      final codes = {
        for (final channel in uri.queryParameters['ex_ch']!.split('|'))
          channel.substring(4, channel.length - 3),
      }.toList();
      boardAsked.add(codes);
      final now = board;
      if (now == null) return const MarketResponse(403, '');
      return MarketResponse(
        200,
        jsonEncode({
          'msgArray': [
            for (final code in codes)
              if (now.$2[code] case (final last, final before)?)
                {'c': code, 'z': last, 'y': before, 'd': now.$1},
          ],
        }),
      );
    }
    return const MarketResponse(200, '{"stat":"很抱歉，沒有符合條件的資料!"}');
  }
}

/// The clock of a phone in Taiwan, at [_at].
final class _Now implements Clock {
  _Now(this._at);

  final DateTime Function() _at;

  @override
  UtcInstant now() => UtcInstant(_at());

  @override
  BusinessDate today() => BusinessDate.of(_at().add(const Duration(hours: 8)));
}

/// A listed stock (2330) and one traded over the counter (6488) around
/// Tuesday 2026-12-15, a trading day: TWSE's day list of it comes the next
/// morning, TPEx's in the evening, and the quote board has both once the
/// session is over.
void main() {
  late _Exchanges exchanges;
  late EncryptedDatabase store;
  late DateTime now;

  /// What the phone remembers of the board from one start to the next.
  late BoardAsked boardAsked;

  /// Taipei's clock, eight hours ahead of UTC.
  DateTime taipei(int month, int day, int hour, [int minute = 0]) =>
      DateTime.utc(
        2026,
        month,
        day,
        hour,
        minute,
      ).subtract(const Duration(hours: 8));

  /// The book opened on [now], its own gateway with it, as after a start.
  SqlLedgerDataSource opened() => SqlLedgerDataSource(
    store,
    clock: _Now(() => now),
    boardAnswers: boardAsked,
    market: MarketDataGateway(
      transport: exchanges,
      clock: () => now,
      pause: (_) async {},
    ),
  );

  setUp(() async {
    exchanges = _Exchanges();
    boardAsked = BoardAsked();
    final directory = Directory.systemTemp.createTempSync('late-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final vault = LedgerVault(
      directory,
      codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
    );
    final (open, _) = await vault.create('market password');
    addTearDown(open.close);
    store = open.store;
    // Monday's closes, kept on Monday evening's later lists.
    now = taipei(12, 15, 9);
    exchanges
      ..listed = ('1151214', const {'2330': ('1000', '5')})
      ..counter = ('1151214', const {'6488': ('400', '2')});
    await opened().refreshQuotes(['2330', '6488']);
    exchanges.boardAsked.clear();
  });

  double? price(SqlLedgerDataSource data, String code) => [
    for (final h in data.market().holdings)
      if (h.code == code) h.price,
  ].firstOrNull;

  /// [code]'s price, move and day as kept.
  (double?, double?, DateTime?) kept(SqlLedgerDataSource data, String code) =>
      (price(data, code), data.market().moves[code], data.market().days[code]);

  final monday = DateTime.utc(2026, 12, 14);
  final tuesday = DateTime.utc(2026, 12, 15);

  for (final (hour, minute) in [(13, 0), (14, 0), (14, 29)]) {
    test('$hour:$minute, the session not over: Monday\'s closes are the '
        'latest, and the board is not asked', () async {
      now = taipei(12, 15, hour, minute);
      exchanges.board = (
        '20261215',
        const {'2330': ('985', '1000'), '6488': ('404', '400')},
      );
      final data = opened();
      await data.refreshQuotes(['2330', '6488']);
      expect(exchanges.boardAsked, isEmpty);
      expect(kept(data, '2330'), (1000, 5, monday));
      expect(kept(data, '6488'), (400, 2, monday));
    });
  }

  test('20:00: TPEx\'s list is of the day, TWSE\'s of the day before: the '
      'listed stock alone is asked of the board', () async {
    now = taipei(12, 15, 20);
    exchanges
      ..counter = ('1151215', const {'6488': ('404', '4')})
      ..board = (
        '20261215',
        const {'2330': ('985', '1000'), '6488': ('404', '400')},
      );
    final data = opened();
    expect(await data.refreshQuotes(['2330', '6488']), isTrue);
    expect(exchanges.boardAsked, [
      ['2330'],
    ]);
    expect(kept(data, '2330'), (985, -15, tuesday));
    expect(kept(data, '6488'), (404, 4, tuesday));
  });

  test('05:00 the next morning, TWSE\'s list not out yet: the day just '
      'closed is still asked for, and the list, once out, takes its '
      'place', () async {
    now = taipei(12, 16, 5);
    exchanges
      ..counter = ('1151215', const {'6488': ('404', '4')})
      ..board = ('20261215', const {'2330': ('985', '1000')});
    final data = opened();
    await data.refreshQuotes(['2330', '6488']);
    expect(kept(data, '2330'), (985, -15, tuesday));
    // 09:30: the list is out, and the board shows the new session.
    now = taipei(12, 16, 9, 30);
    exchanges
      ..listed = ('1151215', const {'2330': ('985.5', '-14.5')})
      ..board = ('20261216', const {'2330': ('990', '985')})
      ..boardAsked.clear();
    final later = opened();
    await later.refreshQuotes(['2330', '6488']);
    expect(exchanges.boardAsked, isEmpty);
    expect(kept(later, '2330'), (985.5, -14.5, tuesday));
  });

  test('a day list still of the day before does not undo the close the '
      'board gave', () async {
    now = taipei(12, 15, 15);
    exchanges.board = ('20261215', const {'2330': ('985', '1000')});
    await opened().refreshQuotes(['2330']);
    now = taipei(12, 15, 21);
    final data = opened();
    await data.refreshQuotes(['2330']);
    expect(kept(data, '2330'), (985, -15, tuesday));
    // Once for the day: it has it.
    expect(exchanges.boardAsked, hasLength(1));
  });

  test('over a weekend Friday\'s closes are the latest', () async {
    // Saturday 2026-12-19, 10:00: both lists are of Friday.
    now = taipei(12, 19, 10);
    exchanges
      ..listed = ('1151218', const {'2330': ('1010', '10')})
      ..counter = ('1151218', const {'6488': ('410', '1')});
    final data = opened();
    await data.refreshQuotes(['2330', '6488']);
    expect(exchanges.boardAsked, isEmpty);
    expect(kept(data, '2330').$3, DateTime.utc(2026, 12, 18));
    // Late on Sunday too, whatever the hour.
    now = taipei(12, 20, 20);
    await opened().refreshQuotes(['2330', '6488']);
    expect(exchanges.boardAsked, isEmpty);
  });

  test('on a day off in the exchanges\' table the day before is the '
      'latest', () async {
    // Friday 2027-01-01, 20:00; 2026-12-31 was the last session.
    now = DateTime.utc(2027, 1, 1, 12);
    exchanges.listed = ('1151231', const {'2330': ('1010', '10')});
    final data = opened();
    await data.refreshQuotes(['2330']);
    expect(exchanges.boardAsked, isEmpty);
    expect(kept(data, '2330').$3, DateTime.utc(2026, 12, 31));
  });

  test('opened a minute after the close, the board not up to date yet: the '
      'stocks it has no close of the day for are asked for again an hour '
      'later, the others not', () async {
    now = taipei(12, 15, 14, 31);
    // 6488 is there; 2330 has no last trade (「-」).
    exchanges.board = (
      '20261215',
      const {'2330': ('-', '1000'), '6488': ('404', '400')},
    );
    await opened().refreshQuotes(['2330', '6488']);
    expect(kept(opened(), '6488'), (404, 4, tuesday));
    expect(kept(opened(), '2330'), (1000, 5, monday));
    exchanges
      ..board = ('20261215', const {'2330': ('985', '1000')})
      ..boardAsked.clear();
    now = taipei(12, 15, 15, 30);
    await opened().refreshQuotes(['2330', '6488']);
    expect(exchanges.boardAsked, isEmpty);
    now = taipei(12, 15, 15, 31);
    await opened().refreshQuotes(['2330', '6488']);
    expect(exchanges.boardAsked, [
      ['2330'],
    ]);
    expect(kept(opened(), '2330'), (985, -15, tuesday));
  });

  test('a session called off (a typhoon): no source has the day, and the '
      'board is asked three times an hour apart, not at every look', () async {
    now = taipei(12, 15, 15);
    exchanges.board = (
      '20261214',
      const {'2330': ('1000', '995'), '6488': ('400', '398')},
    );
    final data = opened();
    await data.refreshQuotes(['2330', '6488']);
    expect(exchanges.boardAsked, [
      ['2330', '6488'],
    ]);
    // At 15:00, 16:00 and 19:00; at 16:30 too soon, then no more.
    for (final (hour, minute, asked) in [
      (15, 59, 1),
      (16, 0, 2),
      (16, 30, 2),
      (19, 0, 3),
      (21, 0, 3),
      (23, 0, 3),
    ]) {
      now = taipei(12, 15, hour, minute);
      await data.refreshQuotes(['2330', '6488']);
      expect(exchanges.boardAsked, hasLength(asked), reason: '$hour:$minute');
    }
    // Nor after another start of the app; a stock bought since is.
    now = taipei(12, 16, 9);
    exchanges.boardAsked.clear();
    await opened().refreshQuotes(['2330', '6488', '2317']);
    expect(exchanges.boardAsked, [
      ['2317'],
    ]);
    expect(kept(data, '2330'), (1000, 5, monday));
    expect(kept(data, '6488'), (400, 2, monday));
  });

  test('a move that is not from the close of the session before is none: '
      'a stock gone without its dividend, which TWSE\'s list writes 0 for '
      'and the board counts from the price less the dividend', () async {
    now = taipei(12, 15, 20);
    exchanges.board = ('20261215', const {'2330': ('985', '990')});
    await opened().refreshQuotes(['2330']);
    expect(kept(opened(), '2330'), (985, null, tuesday));
    now = taipei(12, 16, 9, 30);
    exchanges.listed = ('1151215', const {'2330': ('985', '0.0000')});
    await opened().refreshQuotes(['2330']);
    expect(kept(opened(), '2330'), (985, null, tuesday));
    // Read again, as most days it is, by then kept of that day.
    await opened().refreshQuotes(['2330']);
    expect(kept(opened(), '2330'), (985, null, tuesday));
    // The day after counts from that close again, down to a move of none.
    now = taipei(12, 17, 9, 30);
    exchanges.listed = ('1151216', const {'2330': ('985', '0.0000')});
    await opened().refreshQuotes(['2330']);
    expect(kept(opened(), '2330').$2, 0);
  });

  test('a move is taken as the exchange gives it where the close of the '
      'session before is not kept', () async {
    // Wednesday's list, with Tuesday's close never fetched.
    now = taipei(12, 17, 9, 30);
    exchanges.listed = ('1151216', const {'2330': ('985', '0.0000')});
    await opened().refreshQuotes(['2330']);
    expect(kept(opened(), '2330').$2, 0);
  });

  test('a board that refuses leaves Monday\'s close, and is asked again at '
      'the next look', () async {
    now = taipei(12, 15, 20);
    exchanges
      ..counter = ('1151215', const {'6488': ('404', '4')})
      ..board = null;
    final data = opened();
    await data.refreshQuotes(['2330', '6488']);
    expect(kept(data, '2330'), (1000, 5, monday));
    expect(kept(data, '6488'), (404, 4, tuesday));
    now = taipei(12, 15, 20, 30);
    exchanges.board = ('20261215', const {'2330': ('985', '1000')});
    await data.refreshQuotes(['2330', '6488']);
    expect(exchanges.boardAsked, hasLength(2));
    expect(kept(data, '2330'), (985, -15, tuesday));
  });

  test('a board close far from the exchange\'s last one is not taken over '
      'it', () async {
    now = taipei(12, 15, 20);
    // 1,000 to 840 is 16% down: past the 15% the two may differ by.
    exchanges.board = ('20261215', const {'2330': ('840', '1000')});
    final data = opened();
    await data.refreshQuotes(['2330']);
    expect(kept(data, '2330'), (1000, 5, monday));
    // It did have a close of the day: nothing is asked for again.
    now = taipei(12, 15, 22);
    await data.refreshQuotes(['2330']);
    expect(exchanges.boardAsked, hasLength(1));
  });

  /// The book opened on [now] with 1,000 shares of each stock.
  Future<Ledger> holding(SqlLedgerDataSource data) async {
    final ledger = await data.load();
    final bank = Account(ledger.newId(), '證券戶', AccountKind.bank, 2000000);
    ledger.accountCommands.addAccount(bank);
    for (final (code, amount) in [('2330', 900000), ('6488', 300000)]) {
      ledger.entryCommands.add(
        Entry(
          id: ledger.newId(),
          date: DateTime.utc(2026, 12),
          type: EntryType.buy,
          amount: amount,
          account: bank.id,
          category: '投資',
          holding: code,
          shares: 1000,
        ),
      );
    }
    await ledger.settled;
    return ledger;
  }

  test('a listed stock and one over the counter, the board refusing: the '
      'day\'s figure is of the one that has it, not of two days', () async {
    now = taipei(12, 15, 20);
    final data = opened();
    await holding(data);
    exchanges
      ..counter = ('1151215', const {'6488': ('404', '4')})
      ..board = null;
    await data.refreshQuotes(['2330', '6488']);
    final behind = await opened().load();
    expect(behind.marketData.quotedOn, tuesday);
    // 1,000 shares of 6488, up 4 from 400.
    expect(behind.holdings.dayChange, 4000);
    expect(behind.holdings.worthBeforeDay, 400000);
    expect(behind.holdings.lateCloses, 1);
    // Both are still worth their last closes: 1,000,000 + 404,000.
    expect(behind.holdings.marketValue, 1404000);
    // The board answers: both are of the day, and none is late.
    exchanges.board = ('20261215', const {'2330': ('985', '1000')});
    now = taipei(12, 15, 21);
    await opened().refreshQuotes(['2330', '6488']);
    final both = await opened().load();
    // 4,000 up and 15 x 1,000 down, of 1,400,000.
    expect(both.holdings.dayChange, -11000);
    expect(both.holdings.worthBeforeDay, 1400000);
    expect(both.holdings.lateCloses, 0);
  });

  test('a session called off says nothing is late', () async {
    now = taipei(12, 15, 20);
    final data = opened();
    await holding(data);
    exchanges.board = (
      '20261214',
      const {'2330': ('1000', '995'), '6488': ('400', '398')},
    );
    await data.refreshQuotes(['2330', '6488']);
    final ledger = await opened().load();
    expect(ledger.marketData.quotedOn, monday);
    expect(ledger.holdings.lateCloses, 0);
    // Monday's move: 1,000 x 5 and 1,000 x 2.
    expect(ledger.holdings.dayChange, 7000);
  });
}
