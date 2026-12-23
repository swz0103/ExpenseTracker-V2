import 'theme.dart';

/// The home-screen widget 本月概況 as the phone draws it, for the web
/// preview and for 設定 › 桌面小工具: `WidgetFace` at full size
/// (summary_widget.xml) and `WidgetRow` one row high (quick_widget.xml),
/// from the snapshot the app writes (home_widget.dart). Its colours are
/// the widget's own (res/values*/colors.xml): light, or dark when the
/// phone is, as the app's own themes.
abstract final class WidgetColors {
  static const card = Shade(0xFFFFFFFF, 0xFF2F373C);
  static const ink = Shade(0xFF26323A, 0xFFB9C3C7);
  static const muted = Shade(0xFF525D63, 0xFFA6B0B4);
  static const track = Shade(0xFFEEF1EF, 0xFF252D31);
  static const accent = Shade(0xFF35657A, 0xFF81B7D0);

  /// The budget's bar and today's among the days; the other days' weaker.
  static const fill = Shade(0xFF35657A, 0xFF2A6F8B);
  static const bar = Shade(0xFFA9C0C8, 0xFF385B6A);
  static const pace = Shade(0xFFC9A34A, 0xFFC2AB7B);

  /// Words that warn, in [pace]'s gold: on the light card deep enough to
  /// be read, which the mark on the bar need not be.
  static const near = Shade(0xFF80621F, 0xFFC2AB7B);
  static const dot = Shade(0xFFD5DAD7, 0xFF55626A);
  static const expense = Shade(0xFF9F4535, 0xFFD79E92);
  static const income = Shade(0xFF276B58, 0xFF7FBDA8);

  /// The round − and ＋, and the mark on them: on the dark theme as
  /// `solidFill` fills a button in the app.
  static const expenseButton = Shade(0xFF9F4535, 0xFF905347);
  static const incomeButton = Shade(0xFF276B58, 0xFF257660);
  static const onButton = Shade(0xFFFFFFFF, 0xFFE7ECEE);
  static const expenseTint = Shade(0xFFF3E3DF, 0xFF503B37);
  static const incomeTint = Shade(0xFFDCEBE5, 0xFF314740);

  /// One of 一鍵記, to be tapped: a tint of [accent] on the card.
  static const tile = Shade(0xFFE7EDEF, 0xFF3E4E57);

  /// Each by its name in res/values*/colors.xml, after `widget_`.
  static const all = <String, Shade>{
    'card': card,
    'ink': ink,
    'muted': muted,
    'track': track,
    'accent': accent,
    'fill': fill,
    'bar': bar,
    'pace': pace,
    'near': near,
    'dot': dot,
    'expense': expense,
    'income': income,
    'expense_button': expenseButton,
    'income_button': incomeButton,
    'on_button': onButton,
    'expense_tint': expenseTint,
    'income_tint': incomeTint,
    'tile': tile,
  };
}
