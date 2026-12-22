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
