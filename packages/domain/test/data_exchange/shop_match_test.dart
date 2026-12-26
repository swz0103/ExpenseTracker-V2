import 'package:domain/data_exchange.dart';
import 'package:test/test.dart';

void main() {
  test('as written: only what cannot be seen is passed over', () {
    const match = ShopMatch.written;
    expect(match.same(' 測試早餐\u200b', '測試早餐'), isTrue);
    expect(match.same('測試早餐', '測試早餐信義店'), isFalse);
    expect(match.same('Test Shop', 'test shop'), isFalse);
    expect(match.same('測試早餐', '測試早餐股份有限公司'), isFalse);
  });

  test('as typed: capitals, width and spaces as well', () {
    const match = ShopMatch.typed;
    expect(match.same('Ｔｅｓｔ Shop', 'testshop'), isTrue);
    expect(match.same('測試早餐', '測試早餐股份有限公司'), isFalse);
  });

  test('as called: the company\'s registered name as well', () {
    const match = ShopMatch.called;
    expect(match.same('測試早餐股份有限公司', '測試早餐'), isTrue);
    expect(match.same('測試早餐', '測試書店'), isFalse);
  });

  test('a shop not named is the same only as another not named, but may be '
      'any', () {
    for (final match in ShopMatch.values) {
      expect(match.same('', ''), isTrue);
      expect(match.same('', '測試早餐'), isFalse);
      expect(match.maybe('', '測試早餐'), isTrue);
      expect(match.maybe('測試早餐', ' '), isTrue);
      expect(match.maybe('測試早餐', '測試書店'), isFalse);
    }
  });
}
