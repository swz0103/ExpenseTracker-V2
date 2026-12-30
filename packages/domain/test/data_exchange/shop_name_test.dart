import 'package:domain/data_exchange.dart';
import 'package:test/test.dart';

void main() {
  test('full-width letters and what cannot be seen are made plain', () {
    expect(shopName('ＡｂＣ　早餐店\u200b '), 'AbC 早餐店');
    expect(shopName('GOOGLE*COM'), 'GOOGLE*COM');
    expect(shopName(' '), '');
  });

  test('of a registered name only the name is left, without its branch', () {
    expect(shopName('晨光便利商店股份有限公司竹北第一分公司'), '晨光便利商店');
    expect(shopName('晨光便利商店股份有限公司'), '晨光便利商店');
    expect(shopName('山田戶外有限公司'), '山田戶外');
    expect(shopName('山田戶外（股）公司'), '山田戶外');
    expect(shopName('新加坡商山田娛樂有限公司台灣分公司'), '山田娛樂');
  });

  test('one a bank cut off in the middle of 有限公司 loses what is left of '
      'it', () {
    for (final cut in ['股份有限公', '股份有限', '股份有', '股份', '有限公', '有限']) {
      expect(shopName('山田支付科技$cut'), '山田支付科技', reason: cut);
    }
  });

  test(
    'a name that is no company\'s, or would be left with nothing, is kept',
    () {
      for (final name in ['山田公司福利社', '日商百貨', '有限公司', '山有限公司', '富有']) {
        expect(shopName(name), name);
      }
    },
  );

  test('a name of two characters is a name', () {
    expect(shopName('統一股份有限公司'), '統一');
  });

  test('a name already short stays as it is', () {
    const told = '新加坡商美商山田股份有限公司';
    expect(shopName(shopName(told)), shopName(shopName(shopName(told))));
    expect(shopName(shopName('晨光便利商店股份有限公司')), '晨光便利商店');
  });
}
