import 'theme.dart';

/// The home-screen widget 本月概況 as the phone draws it, for the web
/// preview and for 設定 › 桌面小工具: `WidgetFace` at full size
/// (summary_widget.xml) and `WidgetRow` one row high (quick_widget.xml),
/// from the snapshot the app writes (home_widget.dart). Its colours are
/// the widget's own (res/values*/colors.xml): light, or dark when the
/// phone is, as the app's own themes.
abstract final class WidgetColors {
  static const card = Shade(0xFFFFFFFF, 0xFF2F373C);
  static const ink = Shade(0xFF26323A, 0xFFDDE3E5);
  static const muted = Shade(0xFF7A858B, 0xFFA3AEB3);
  static const day = Shade(0xFF9AA4A9, 0xFF8E9AA0);
  static const track = Shade(0xFFEEF1EF, 0xFF4B5459);
  static const accent = Shade(0xFF35657A, 0xFF98B7C3);
  static const bar = Shade(0xFFA9C0C8, 0xFF5F7D89);
  static const pace = Shade(0xFFC9A34A, 0xFFDDBE73);
  static const dot = Shade(0xFFD5DAD7, 0xFF55626A);
  static const expense = Shade(0xFF9F4535, 0xFFE0A495);
  static const income = Shade(0xFF276B58, 0xFF84BDA8);

  /// The round − and ＋, and the mark on them: on the dark theme as
  /// `chosenFill` fills a button in the app.
  static const expenseButton = Shade(0xFF9F4535, 0xFF93564A);
  static const incomeButton = Shade(0xFF276B58, 0xFF347764);
  static const onButton = Shade(0xFFFFFFFF, 0xFFEEF3F5);
  static const expenseTint = Shade(0xFFF3E3DF, 0xFF513C38);
  static const incomeTint = Shade(0xFFDCEBE5, 0xFF314740);
}
