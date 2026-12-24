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

/// The demo book's notes that name a month or a season, for a copy of it
/// written on another day.
abstract final class DemoMonthWords {
  static const _anyMonth = {'十月薪資': '每月薪資', '聖誕禮物': '生日禮物', '春節紅包': '婚禮紅包'};

  /// [note] as the same entry of [month] says it.
  static String moved(String note, int month) =>
      note.endsWith('月房租') ? '$month月房租' : _anyMonth[note] ?? note;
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

/// The ministry's monthly mail the demo book's 通知匣 was read from: a
/// longer month's e-invoices, their file laid out as the ministry does.
abstract final class DemoInvoiceMailWords {
  /// The day of September 2026, the shop, the sum, and what was bought.
  static const bought = [
    ('28', '全聯福利中心', 236, '雞蛋'),
    ('26', '路易莎咖啡', 95, '美式咖啡'),
    ('24', '誠品書店', 450, '小說'),
    ('22', '全家便利商店', 58, '御飯糰'),
    ('19', '台灣中油', 1050, '95 無鉛'),
    ('16', '屈臣氏', 329, '洗髮精'),
    ('11', '麥當勞', 169, '套餐'),
    ('08', '全聯福利中心', 412, '衛生紙'),
    ('03', '八方雲集', 110, '鍋貼'),
  ];

  static String file() => [
    '表頭=M|載具名稱|載具號碼|發票日期|商店統編|商店店名|發票號碼|總金額|發票狀態|',
    for (final (i, (day, shop, sum, item)) in bought.indexed) ...[
      'M|手機條碼|/ABC1234|202609$day|12345678|$shop|'
          'EF1000000$i|$sum|開立|',
      'D|EF1000000$i|$sum|$item|',
    ],
  ].join('\n');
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
