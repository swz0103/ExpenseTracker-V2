import 'package:domain/investments.dart' show Holding;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/short_names.dart';

void main() {
  test('an ETF goes by its name without the issuer, and 台灣 where enough '
      'is left', () {
    for (final (whole, short) in [
      ('元大台灣50', '台灣50'),
      ('國泰永續高股息', '永續高股息'),
      ('群益台灣精選高息', '精選高息'),
      ('復華台灣科技優息', '科技優息'),
      ('元大美債20年', '美債20年'),
      // Short enough whole.
      ('元大高股息', '元大高股息'),
      ('富邦台50', '富邦台50'),
      // No issuer known, or too little left to know it by.
      ('某某世界股票基金', '某某世界股票基金'),
      ('第一金寶島', '第一金寶島'),
    ]) {
      expect(shortNameOf(whole), short, reason: whole);
    }
  });

  group('the names of a book', () {
    const held = [
      Holding('0050', '元大台灣50', shares: 1, price: 1, cost: 1, change: 0),
      Holding('2330', '台積電', shares: 1, price: 1, cost: 1, change: 0),
      Holding('00679B', '元大美債20年', shares: 1, price: 1, cost: 1, change: 0),
      Holding('00696B', '富邦美債20年', shares: 1, price: 1, cost: 1, change: 0),
      Holding('2882', '國泰金控股份', shares: 1, price: 1, cost: 1, change: 0),
      Holding('9999', '', shares: 1, price: 1, cost: 1, change: 0),
    ];

    Map<String, String> names([Map<String, String> kept = const {}]) =>
        shortNames(
          held,
          isEtf: (code) => code.startsWith('00'),
          kept: (code) => kept[code],
        );

    test('short, a stock whole; two alike whole, and none by its code', () {
      expect(names(), {
        '0050': '台灣50',
        '2330': '台積電',
        '00679B': '元大美債20年',
        '00696B': '富邦美債20年',
        '2882': '國泰金控股份',
        '9999': '9999',
      });
    });

    test('the name the person gave comes first', () {
      expect(names({'2330': '台積'})['2330'], '台積');
      expect(names({'00679B': '美債20年'})['00679B'], '美債20年');
    });
  });
}
