// Exception to ledger words: the starter categories' names are data a
// new book keeps (and renames as it likes), not words the screens say.
import 'package:core/foundation_values.dart' show PublicId;
import 'package:ledger_entries/model.dart'
    show
        Entry,
        bookedNames,
        dividendCategory,
        feeCategory,
        interestCategory,
        otherIncomeCategory;

/// The names of the categories a new book starts with ([starterCategories]),
/// which the demo book's entries are written under too. A book renames
/// them as it likes: what reads one in any book goes by its mark
/// (`Category.icon`), and by the name only when no category has it.
const starterHome = '居家生活';
const starterFood = '飲食日常';
const starterTravel = '交通通勤';
const starterShopping = '購物休閒';
const starterSubscriptions = '訂閱服務';
const starterSalary = '薪資收入';

/// The categories a new book starts with, with their marks and colours,
/// each with an id of its own: the one list, which the demo book is
/// seeded with too, so the preview looks as a new book does.
List<Category> starterCategories() => [
  Category(starterHome, 'home', 0xFF5C9A83),
  Category(starterFood, 'food', 0xFFD08B5B),
  Category(starterTravel, 'travel', 0xFF5B8DB0),
  Category(starterShopping, 'bag', 0xFF8E7CC0),
  Category(starterSubscriptions, 'subscription', 0xFFC9A34A),
  Category(feeCategory, 'other', 0xFFB07A8C),
  Category(starterSalary, 'salary', 0xFF2F7A65, income: true),
  Category(dividendCategory, 'dividend', 0xFF5A6FA8, income: true),
  Category(otherIncomeCategory, 'income', 0xFF4E8A9A, income: true),
];

/// The category a loan repayment's interest is spending under,
/// called [name], as a book that has none yet is given it the first time
/// one is saved.
Category interestCategoryRecord([String name = interestCategory]) =>
    Category(name, 'coins', 0xFF9A7B4F);

/// The names a loan's interest is given as spending, in turn, when the
/// book has no spending category for it yet: 利息, or when an income
/// category is called that (bank interest earned), these.
const interestCategoryNames = [interestCategory, '貸款利息', '利息支出'];

/// The spending category a repayment of [loan]'s interest goes under in
/// a book whose categories [named] finds by name (null for none), and
/// whose entries are [newestFirst]:
/// the one the latest interest paid into [loan] went under, which a
/// rename takes along; else the one the latest interest of any loan
/// went under; else the first of [interestCategoryNames] kept as
/// spending, or free, given back as `add`, to be made with the save.
/// A payment dated after [today] (預定) does not decide it, nor does an
/// archived or income category. Null `name` when every name is taken:
/// the fee stays 手續費.
({String? name, Category? add}) loanInterestCategory(
  Category? Function(String name) named,
  Iterable<Entry> newestFirst, {
  required String loan,
  required DateTime today,
}) {
  String? anyLoan;
  for (final e in newestFirst) {
    final kept = e.feeAs;
    if (kept == null || e.date.isAfter(today)) continue;
    if (named(kept) case final c? when !c.income && !c.archived) {
      if (e.to == loan) return (name: kept, add: null);
      anyLoan ??= kept;
    }
  }
  if (anyLoan != null) return (name: anyLoan, add: null);
  for (final name in interestCategoryNames) {
    final found = named(name);
    if (found == null) return (name: name, add: interestCategoryRecord(name));
    if (!found.income && !found.archived) return (name: name, add: null);
  }
  return (name: null, add: null);
}

/// What the app books under [name] of [bookedNames] goes under among
/// [categories]: the one of that name, else the one standing for it
/// ([Category.standsFor]), else [name] itself, as a book whose one was
/// never kept has it.
String standingName(Iterable<Category> categories, String name) {
  String? standing;
  for (final c in categories) {
    if (c.name == name) return name;
    if (c.standsFor.contains(name)) standing ??= c.name;
  }
  return standing ?? name;
}

final class Category {
  /// A new category has an [id] of its own unless it is given one, as when
  /// it is read back.
  Category(
    this.name,
    this.icon,
    this.color, {
    String? id,
    this.income = false,
    this.parent,
    this.archived = false,
    this.place,
    this.outsideBudget = false,
    this.standsFor = const [],
  }) : id = id ?? PublicId.generate().value;

  /// A name the book has no category for, such as one since deleted:
  /// shown in grey with the plain mark.
  ///
  /// It has no id and is never kept.
  const Category.unknown(this.name)
    : id = '',
      icon = 'other',
      color = 0xFF8C8C80,
      income = false,
      parent = null,
      archived = false,
      place = null,
      outsideBudget = false,
      standsFor = const [];

  /// What the category is known by for good: a name can change, an id does
  /// not. Entries, budgets and recurring items are kept under it.
  final String id;

  final String name;

  /// A key into the app's icon set, such as `food`.
  final String icon;

  /// Its colour as ARGB, as the user picked it; the look softens it on
  /// the dark theme when painting.
  final int color;
  final bool income;

  /// The category this one sits under, if any.
  final String? parent;

  /// No longer offered for new entries; its history stays.
  final bool archived;

  /// Where it stands on 分類 and in the composer's row, as dragged there;
  /// null for one never moved, which follows the placed ones.
  final int? place;

  /// Whether its spending, and that of the categories under it, is left
  /// out of the whole budget, as money put into investments may be. It is
  /// spending all the same, and a budget of its own counts it.
  final bool outsideBudget;

  /// Those of [bookedNames] this category took on: it was called so when
  /// it was given another name, or the one called so (or standing for it)
  /// was merged into it. What the app books under such a name by itself
  /// goes under this one while no category is called that; one category
  /// at most stands for each.
  final List<String> standsFor;

  /// This category under another [id]: the one an edited copy built
  /// afresh must keep, to stay the same category.
  Category withId(String id) => Category(
    name,
    icon,
    color,
    id: id,
    income: income,
    parent: parent,
    archived: archived,
    place: place,
    outsideBudget: outsideBudget,
    standsFor: standsFor,
  );

  Category copyWith({
    String? name,
    String? parent,
    bool clearParent = false,
    bool? archived,
    int? place,
    bool? outsideBudget,
    List<String>? standsFor,
  }) => Category(
    name ?? this.name,
    icon,
    color,
    id: id,
    income: income,
    parent: clearParent ? null : parent ?? this.parent,
    archived: archived ?? this.archived,
    place: place ?? this.place,
    outsideBudget: outsideBudget ?? this.outsideBudget,
    standsFor: standsFor ?? this.standsFor,
  );
}

/// [loanInterestCategory] of [loan] for an import: the categories
/// [byName] finds (one with no id is none) or [adding] already holds,
/// the entries [entries] oldest day first (by day, not as written); a
/// category to make is added to [adding].
String? loanInterestAmong(
  Category Function(String name) byName,
  List<Entry> entries,
  List<Category> adding, {
  required String loan,
  required DateTime today,
}) {
  final (:name, :add) = loanInterestCategory(
    (name) {
      for (final c in adding) {
        if (c.name == name) return c;
      }
      final found = byName(name);
      return found.id.isEmpty ? null : found;
    },
    entries.reversed,
    loan: loan,
    today: today,
  );
  if (add != null) adding.add(add);
  return name;
}
