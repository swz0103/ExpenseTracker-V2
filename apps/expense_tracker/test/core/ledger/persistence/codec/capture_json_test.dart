import 'dart:convert';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/capture_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_fields.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/captures.dart';

void main() {
  Map<String, Object?> kept(Capture c) =>
      jsonDecode(jsonEncode(captureToJson(c))) as Map<String, Object?>;

  test('a capture reads back whole; one with little told keeps only that', () {
    final whole = captureOf(
      'a',
      kind: '餐飲',
      invoice: '拿鐵 發票 AB12345678',
      text: '消費通知',
      unverified: true,
      state: CaptureState.booked,
    ).heardAs(captureOf('w', from: 'wallet', unverified: true));
    final back = captureFromJson(kept(whole));
    expect(kept(back), kept(whole));
    expect((back.at, back.state), (whole.at, CaptureState.booked));
    expect(back.sources, whole.sources);
    expect(
      (back.kind, back.invoice, back.text, back.unverified),
      ('餐飲', '拿鐵 發票 AB12345678', '消費通知', true),
    );
    expect({...kept(whole).keys, 'trade'}, recordFields['capture']);

    final plain = captureOf('b', merchant: '', lastFour: null);
    expect(kept(plain).keys, ['id', 'amount', 'day', 'minute', 'sources']);
    final read = captureFromJson(kept(plain));
    expect(
      (read.merchant, read.lastFour, read.kind, read.unverified, read.state),
      ('', null, null, false, CaptureState.waiting),
    );
  });

  test('what no capture has is a slip', () {
    final good = kept(captureOf('a'));
    for (final (key, value) in <(String, Object?)>[
      ('minute', 1440),
      ('minute', -1),
      ('day', '2026-13-01'),
      ('sources', <Object?>[]),
      ('sources', null),
      ('sources', <Object?>[1]),
      ('state', 'later'),
      ('id', null),
    ]) {
      expect(
        () => captureFromJson({...good, key: value}),
        throwsFormatException,
        reason: '$key: $value',
      );
    }
  });

  test('a trade reads back whole, beside its words and no amount', () {
    final sale = tradedOf(
      't',
      sell: true,
      fee: 21,
      tax: 150,
      dayTrade: true,
      agrees: false,
    );
    expect(kept(sale), {
      'id': 't',
      'amount': 0,
      'day': '2026-12-18',
      'minute': 0,
      'text': '賣出 台灣範例 1000 股',
      'trade': {
        'sell': true,
        'name': '台灣範例',
        'code': '9901',
        'shares': 1000,
        'price': 50.05,
        'amount': 50050,
        'fee': 21,
        'tax': 150,
        'dayTrade': true,
        'differs': true,
        'settles': '2026-12-22',
      },
      'sources': [
        {'id': 't', 'from': 'cathayTrades'},
      ],
    });
    final back = captureFromJson(kept(sale));
    expect(kept(back), kept(sale));
    expect(back.trade?.settles, DateTime.utc(2026, 12, 22));
    expect((back.trade?.agrees, back.trade?.price), (false, 50.05));
    // A price without cents may come back written without them.
    final trade = kept(sale)['trade']! as Map<String, Object?>;
    final whole = captureFromJson({
      ...kept(sale),
      'trade': {...trade, 'price': 50},
    });
    expect(whole.trade?.price, 50.0);

    // A buy, its stock known by name alone: what is not so is left out.
    final plain = Capture.traded(
      id: 'p',
      at: DateTime.utc(2026, 12, 18),
      trade: const CaptureTrade(
        sell: false,
        name: '台灣範例',
        shares: 10,
        amount: 500,
      ),
      text: '買進',
      sources: const [CaptureSource('p', 'cathayTrades')],
    );
    expect(kept(plain)['trade'], {'name': '台灣範例', 'shares': 10, 'amount': 500});
    final read = captureFromJson(kept(plain)).trade!;
    expect(
      (read.sell, read.code, read.fee, read.tax, read.agrees, read.settles),
      (false, null, 0, 0, true, null),
    );
    expect(read.price, isNull);
  });

  test('a trade written as a later version would is told by its words, and '
      'kept', () {
    final good = kept(tradedOf('t'));
    final trade = good['trade']! as Map<String, Object?>;
    expect(unknownFields('capture', good), isNull);
    for (final later in <Object?>[
      {...trade, 'currency': 'USD'},
      {...trade, 'shares': 1.5},
      {...trade, 'settles': 'someday'},
      {...trade, 'settles': '2026-02-30'},
      {...trade, 'fee': '20'},
      {...trade, 'price': '50.05'},
      {...trade}..remove('name'),
      ['買進'],
    ]) {
      final json = {...good, 'trade': later};
      final read = captureFromJson(json);
      expect((read.trade, read.text), (null, '買進 台灣範例 1000 股'));
      expect(unknownFields('capture', json), {
        'trade': later,
      }, reason: '$later');
    }
  });

  test('digits that are no card are none', () {
    final odd = captureFromJson({...kept(captureOf('a')), 'lastFour': '12'});
    expect(odd.lastFour, isNull);
  });
}
