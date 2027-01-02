import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/stock_names.dart';

void main() {
  final names = StockNames(const {
    '2330': '台積電',
    '0050': '元大台灣50',
    '00631L': '元大台灣50正2',
    '00999': '示範永續高股息',
    '1101': '台泥',
    '1101B': '台泥乙特',
    '1': '同名',
    '2': '同名',
  });

  test('a name is its own stock, whatever its width, spaces and 臺', () {
    expect(names.codeOf('台積電'), '2330');
    expect(names.codeOf('元大臺灣５０'), '0050');
    expect(names.codeOf(' 元大台灣50 正2 '), '00631L');
  });

  test('by the very name, one cut short or like it is none', () {
    expect(names.codeNamed('台積電'), '2330');
    expect(names.codeNamed('元大臺灣５０'), '0050');
    for (final name in ['示範永續高股', '示範永續高股息基金', '同名', '沒有這檔', '']) {
      expect(names.codeNamed(name), isNull, reason: name);
    }
  });

  test('one cut short is the only stock that begins so', () {
    expect(names.codeOf('示範永續高股'), '00999');
    expect(names.codeOf('示範永續高股息基金'), '00999');
    // Two begin so, or too little is left to tell.
    expect(names.codeOf('元大台灣'), isNull);
    expect(names.codeOf('示範'), isNull);
    expect(names.codeOf('同名'), isNull);
    expect(names.codeOf('沒有這檔'), isNull);
  });

  test('what is typed finds by code or name, the nearest first', () {
    expect(names.like('1101'), [('1101', '台泥'), ('1101B', '台泥乙特')]);
    expect(names.like('台灣50').map((s) => s.$1), ['0050', '00631L']);
    expect(names.like('00', most: 1), hasLength(1));
    expect(names.like(' '), isEmpty);
  });

  test('a code typed is known by its shape, those of six characters too', () {
    for (final (typed, code) in [
      ('2330', '2330'),
      (' 2881a ', '2881A'),
      ('00679b', '00679B'),
      // A receipt, two notes, a real estate trust and 台新新光己特.
      ('910322', '910322'),
      ('020028', '020028'),
      ('02001l', '02001L'),
      ('01001t', '01001T'),
      ('2887z1', '2887Z1'),
    ]) {
      expect(stockCodeIn(typed), code);
    }
    for (final typed in ['', '台積電', '12345', '0123', '030001', '9103221']) {
      expect(stockCodeIn(typed), isNull, reason: typed);
    }
  });
}
