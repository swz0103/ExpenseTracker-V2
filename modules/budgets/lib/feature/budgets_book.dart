import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/status_look.dart';
import 'package:flutter/widgets.dart';
import 'package:ledger_accounts/model.dart' show Category;
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import '../calc/budget_service.dart';
import '../calc/budget_status.dart';

import 'package:ledger_entries/model/budget.dart';

import '../model/budget_book.dart';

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

  /// An amount tapped to change it with the [calculator], read out as
  /// its label.
  final Widget Function({
    required String label,
    required VoidCallback? onTap,
    required Widget child,
  })
  amountTap;
}

/// The book as 預算管理 draws it: [reads], what the page reads and
/// changes; [view], the page's book (what it follows); and [looks].
final class BudgetsBook implements BudgetBook {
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

  Shown get _shown => Shown(amountsHidden);

  /// [value] as the page writes an amount, dots when amounts are hidden.
  String money(int value) => _shown.money(value);

  /// [value] as a screen reader says it (`3,321 元`), 金額已隱藏 when
  /// amounts are hidden.
  String spoken(int value) => _shown.spoken(value, sense: AmountSense.plain);

  /// The glyph of a category's [icon].
  Glyph glyphOf(String icon) => looks.glyphOf(icon);

  @override
  BudgetService get service => reads.service;

  @override
  bool get amountsHidden => reads.amountsHidden;

  @override
  List<Category> get spendingCategories => reads.spendingCategories;

  @override
  Category category(String name) => reads.category(name);

  @override
  List<String> get tags => reads.tags;

  @override
  void setBudget(String category, int limit, {int? warning, bool? carry}) =>
      reads.setBudget(category, limit, warning: warning, carry: carry);

  @override
  // Exception to undo rule: the editor tells it with 復原.
  void Function()? removeBudget(String category) {
    // Exception to undo rule: the editor tells it with 復原.
    return reads.removeBudget(category);
  }

  @override
  DateTime get today => reads.today;

  @override
  DateTime get firstDay => reads.firstDay;

  @override
  int get revision => reads.revision;

  @override
  List<Budget> get budgets => reads.budgets;

  @override
  Budget budgetFor(String category) => reads.budgetFor(category);

  @override
  int expense(int year, int month) => reads.expense(year, month);

  @override
  List<Entry> inMonth(int year, int month) => reads.inMonth(year, month);

  @override
  Entry? byId(String id) => reads.byId(id);

  @override
  String? parentOf(String name) => reads.parentOf(name);
}
