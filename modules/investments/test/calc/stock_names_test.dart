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
}
