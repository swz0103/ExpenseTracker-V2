import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/status_look.dart';
import 'package:design/theme.dart' show AppColors;
import 'package:flutter/widgets.dart';
import 'package:shell/book.dart';

import '../calc/budget_month.dart' show BudgetScope;
import '../calc/budget_status.dart';

import '../model/budget_book.dart';
import '../model/words.dart';

/// What the app draws and asks for 預算管理: a category's icon, the
/// calculator a limit is typed on, and how a budget's status is shown,
/// the one look 更多, the overview and the home widget show too.
final class BudgetsLooks {
  const BudgetsLooks({
    required this.glyphOf,
    required this.calculator,
    required this.statusLook,
    required this.lead,
    required this.figure,
    required this.amountTap,
  });

  /// The glyph of a category's icon name.
  final Glyph Function(String icon) glyphOf;

  /// The calculator: a title over it, starting from an amount, in a
  /// colour; null when closed without a figure.
  final Future<int?> Function(
    BuildContext context, {
    required String title,
    required int initial,
    required Color color,
  })
  calculator;

  /// A budget's status on screen: its words, colour and glyph.
  final StatusLook Function(BudgetStatus status) statusLook;

  /// The word before a budget's figure: 剩, or 超支.
  final String Function(BudgetStatus status) lead;

  /// The figure after [lead]: what is left, or how much over.
  final int Function(BudgetStatus status) figure;

  /// An amount tapped to change it with the [calculator]: `minor` units
  /// of `currency`, shown as its unit (NT\$) and figure (15,000), which it
  /// fits to its width itself, as `AmountFigure` does; it takes no widget
  /// to show, so none can overflow it. Read out as
  /// its label and the amount in words, `spokenAmount`.
  final Widget Function({
    required String label,
    required VoidCallback? onTap,
    required int minor,
    required String currency,
  })
  amountTap;
}

/// A budget's name, glyph and colour ([BudgetsBook.faceOf]).
typedef BudgetFace = ({String name, Glyph glyph, Color color});

/// The book as 預算管理 draws it: [reads], what the page reads and
/// changes; [view], the page's book (what it follows, and whether amounts
/// are hidden); and [looks]. The page reads each from the one that
/// answers it: nothing is forwarded.
final class BudgetsBook {
  const BudgetsBook(this.reads, this.view, this.looks);

  final BudgetBook reads;
  final BookView view;
  final BudgetsLooks looks;

  /// Spending, budgets and categories: a price or a card change leaves
  /// the page as it is.
  Listenable watch() => view.watch(const {
    BookTopic.entries,
    BookTopic.budgets,
    BookTopic.categories,
  });

  Shown get _shown => Shown(view.amountsHidden);

  /// [value] as the page writes an amount, dots when amounts are hidden.
  String money(int value) => _shown.money(value);

  /// [value] as a screen reader says it (`3,321 元`), 金額已隱藏 when
  /// amounts are hidden.
  String spoken(int value) => _shown.spoken(value, sense: AmountSense.plain);

  /// The glyph of a category's [icon].
  Glyph glyphOf(String icon) => looks.glyphOf(icon);

  /// How the budget kept under [key] is shown everywhere: its name, its
  /// glyph and its colour, a category's its own.
  BudgetFace faceOf(String key) {
    final (Glyph glyph, Color color) = switch (BudgetScope.of(key)) {
      BudgetScope.all => (Glyph.cash, AppColors.accent),
      BudgetScope.investing => (Glyph.investment, AppColors.investment),
      BudgetScope.tag => (Glyph.tag, AppColors.accent),
      BudgetScope.category => switch (reads.category(key)) {
        final c => (glyphOf(c.icon), Color(c.color)),
      },
    };
    return (name: BudgetWords.nameOf(key), glyph: glyph, color: color);
  }
}
