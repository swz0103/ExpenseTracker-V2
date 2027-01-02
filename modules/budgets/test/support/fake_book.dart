import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/status_look.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_accounts/model.dart' show Category;
import 'package:ledger_budgets/src/calc/budget_service.dart';
import 'package:ledger_budgets/src/calc/budget_status.dart';
import 'package:ledger_budgets/src/feature/budgets_book.dart';
import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_budgets/src/model/budget_book.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

/// The day the fake books are kept on.
final today = DateTime.utc(2026, 10, 4);

/// A spending of [amount] on [day] of [month] 2026 under [category].
Entry spend(
  String id,
  int amount, {
  int month = 10,
  int day = 2,
  String category = '飲食',
  List<String> tags = const [],
  String? refundOf,
}) => Entry(
  id: id,
  date: DateTime.utc(2026, month, day),
  type: refundOf == null ? EntryType.expense : EntryType.income,
  amount: amount,
  account: 'bank',
  category: category,
  tags: tags,
  refundOf: refundOf,
);

/// Shares bought on [day] of [month] 2026 for [amount], its [fee] beside;
/// sold when [type] says so.
Entry trade(
  String id,
  int amount, {
  int month = 10,
  int day = 2,
  int fee = 0,
  EntryType type = EntryType.buy,
  List<String> tags = const [],
}) => Entry(
  id: id,
  date: DateTime.utc(2026, month, day),
  type: type,
  tags: tags,
  amount: amount,
  account: 'bank',
  category: investmentCategory,
  holding: '2330',
  shares: 10,
  fee: fee,
);

/// A book of a few lists, as the budgets read and change it.
final class FakeBook implements BudgetBook {
  FakeBook({
    List<Entry> entries = const [],
    List<Budget> budgets = const [],
    List<Category>? categories,
    this.tags = const ['旅行'],
    DateTime? today,
    this.amountsHidden = false,
    this.outside = const {},
  }) : entries = [...entries],
       budgets = [...budgets],
       categories =
           categories ??
           [
             Category('飲食', 'food', 0xFF5C9A83),
             Category('早餐', 'food', 0xFF5C9A83, parent: '飲食'),
             Category('交通', 'car', 0xFF4A7FB5),
             Category('薪資', 'salary', 0xFF111111, income: true),
           ],
       day = today ?? DateTime.utc(2026, 10, 4);

  final List<Entry> entries;
  final List<Category> categories;
  DateTime day;
  var changes = 0;

  /// How many times a month's entries were read.
  var monthReads = 0;

  @override
  final List<Budget> budgets;

  @override
  final List<String> tags;

  /// Whether the page's view hides amounts ([FakeView]).
  final bool amountsHidden;

  @override
  late final BudgetService service = BudgetService(this);

  @override
  DateTime get today => day;

  @override
  DateTime get firstDay =>
      entries.isEmpty ? day : entries.map((e) => e.date).reduce(_earlier);

  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

  @override
  int get revision => changes;

  @override
  Budget budgetFor(String category) => budgets.firstWhere(
    (b) => b.category == category,
    orElse: () => Budget(category, 0),
  );

  @override
  Set<String> outside;

  @override
  int expense(int year, int month) {
    var total = 0;
    for (final e in countedOn(inMonth(year, month), day)) {
      total += e.spending;
    }
    return total;
  }

  @override
  List<Entry> inMonth(int year, int month) {
    monthReads++;
    return [
      for (final e in entries)
        if (e.date.year == year && e.date.month == month) e,
    ];
  }

  @override
  Entry? byId(String id) => entries.where((e) => e.id == id).firstOrNull;

  @override
  String? parentOf(String name) =>
      categories.where((c) => c.name == name).firstOrNull?.parent;

  @override
  List<Category> get spendingCategories => [
    for (final c in categories)
      if (!c.income && !c.archived) c,
  ];

  @override
  Category category(String name) => categories.firstWhere(
    (c) => c.name == name,
    orElse: () => Category(name, 'other', 0xFF888888),
  );

  @override
  void setBudget(
    String category,
    int limit, {
    int? warning,
    bool? carry,
    bool? investing,
  }) {
    final old = budgetFor(category);
    budgets.removeWhere((b) => b.category == category);
    budgets.add(
      Budget(
        category,
        limit,
        warning: warning ?? old.warning,
        carry: carry ?? old.carry,
        since: old.since,
        investing: investing ?? old.investing,
      ),
    );
    changes++;
  }

  @override
  void leaveOut(Set<String> categories) {
    outside = categories;
    changes++;
  }

  @override
  void Function()? removeBudget(String category) {
    final at = budgets.indexWhere((b) => b.category == category);
    if (at < 0) return null;
    final was = budgets.removeAt(at);
    changes++;
    return () {
      budgets.insert(at, was);
      changes++;
    };
  }
}

/// The shell's view of a book that never changes: [book]'s day, and its
/// amounts hidden as [FakeBook.amountsHidden] says.
class FakeView implements BookView {
  FakeView(this.book);

  final FakeBook book;

  @override
  DateTime get today => book.today;

  @override
  bool get amountsHidden => book.amountsHidden;

  @override
  Listenable watch(Set<BookTopic> topics) => _never;

  static final _never = ValueNotifier(0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The frame: what the page asked of it.
class FakeNav implements ShellNav {
  final asked = <String>[];

  @override
  void back() => asked.add('back');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What the calculator answers next; null as if closed.
int? calculated;

/// What the app draws, as plain stand-ins.
final looks = BudgetsLooks(
  glyphOf: (icon) => Glyph.tag,
  calculator: (context, {required title, required initial, required color}) =>
      Future.value(calculated),
  statusLook: (status) => StatusLook(
    id: status.runtimeType.toString(),
    words: switch (status) {
      BudgetOver() => '超支',
      BudgetNear() => '快用完',
      BudgetWithin() => '剩',
    },
    color: switch (status) {
      BudgetOver() => AppColors.negative,
      BudgetNear() => Palette.gold,
      BudgetWithin() => AppColors.muted,
    },
    glyph: Glyph.gauge,
    alerts: status is! BudgetWithin,
  ),
  lead: (status) => status is BudgetOver ? '超支' : '剩',
  figure: (status) => switch (status) {
    BudgetWithin(:final left) || BudgetNear(:final left) => left,
    BudgetOver(:final by) => by,
  },
  amountTap:
      ({required label, required onTap, required minor, required currency}) =>
          InkWell(
            onTap: onTap,
            child: Semantics(
              label: '$label ${spokenAmount(minor, currency: currency)}',
              child: AmountFigure(
                unit: currencyLabel(currency),
                figure: figuresIn(minor, currency),
              ),
            ),
          ),
);

/// [book] as the page draws it.
BudgetsBook pageBook(FakeBook book) => BudgetsBook(book, FakeView(book), looks);

/// [child] on a phone's screen.
Widget onScreen(Widget child) => MaterialApp(home: Scaffold(body: child));

/// [Entry]'s year changed, for a book that began the year before.
extension YearOf on Entry {
  Entry copyWithYear(int year) => Entry(
    id: id,
    date: DateTime.utc(year, date.month, date.day),
    type: type,
    amount: amount,
    account: account,
    category: category,
    tags: tags,
    refundOf: refundOf,
  );
}
