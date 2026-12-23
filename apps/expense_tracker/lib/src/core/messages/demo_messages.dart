/// The words the demo book is written with, where they are the app's own
/// to choose.
library;

/// What the demo book saves for.
abstract final class DemoGoalNames {
  static const trip = '東京旅行';
  static const laptop = '換筆電';
  static const rainyDay = '緊急備用金';
  static const camera = '二手相機';
}

/// What the demo book's invoices were for, and the shops they are from.
abstract final class DemoInvoiceWords {
  static const bought = [
    ('便當', '八方雲集'),
    ('延長線', '燦坤'),
    ('拿鐵', '星巴克'),
    ('鮮奶', _market),
    ('95 無鉛', '台灣中油'),
    ('水果', _market),
    ('收納盒', '無印良品'),
    ('麵包', _market),
  ];
  static const _market = '全聯福利中心';
}

/// The notices the demo book's 通知匣 was read from, written as the bank
/// writes them.
abstract final class DemoNoticeWords {
  static const _starbucks = '星巴克信義門市';
  static const _muji = '無印良品';

  /// What each says of the amount, the card, the day in October 2026 with
  /// the minute, and the shop: one on a card the book does not know, one
  /// it seems to have already, and one abroad, which no reader knows yet.
  static const bought = [
    ('NT\$75元', '1234', '04 16:53', 'GOOGLE*YOUTUBE MEMBER'),
    ('NT\$268元', '1234', '04 09:05', 'UBER *TRIP'),
    ('NT\$1,290元', '1234', '03 15:20', _muji),
    ('NT\$135元', '5678', '03 08:41', _starbucks),
    ('US\$12.99', '1234', '02 22:10', 'NOTION LABS'),
    ('NT\$60元', '1234', '01 18:30', '嘟嘟房'),
  ];

  static String notice((String, String, String, String) said) {
    final (amount, card, minute, shop) = said;
    return '【刷卡通知】金額$amount 卡號末四碼$card於 2026/10/$minute在$shop刷卡，'
        '點擊查看消費明細';
  }
}
