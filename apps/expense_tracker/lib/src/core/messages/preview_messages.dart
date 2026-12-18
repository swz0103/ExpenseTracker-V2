/// The words of the web preview's own frame (app/demo/): the phone it
/// draws around the app, the ways to open it, and its unlock.
abstract final class PreviewWords {
  /// The ways the preview's app opens: no password, a password, and the
  /// very first time.
  static const plain = '免密碼';
  static const password = '有密碼';
  static const first = '第一次';

  /// Over the three ways, on the drawn home screen.
  static const pickStart = '預覽：選擇打開 App 的情境';

  /// The preview's unlock with nothing typed.
  static const anyPassword = '請輸入密碼（預覽裡任何密碼都可以）';

  /// The drawn gesture bar, to a screen reader.
  static const home = '回到主畫面';

  /// The other apps drawn on the home screen.
  static const phone = '電話';
  static const messages = '訊息';
  static const camera = '相機';

  /// The made-up daily closes, as their fetch is named.
  static const closes = '收盤價';
}
