import 'package:core/constants/category_colors.dart';
import 'package:core/money/typed_text.dart' show plainText;
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';

/// The categories a file's lines name: the book's, and those the file
/// adds to them ([made]).
final class FileCategories {
  FileCategories(this._book)
    : _byName = {
        for (final c in _book.categories.reversed) plainText(c.name): c,
      };

  final ImportBook _book;

  /// What each name the app books under by itself goes under in the book.
  late final _standing = {
    for (final name in bookedNames.keys)
      name: standingName(_book.categories, name),
  };

  /// The categories the file adds, in the order its lines name them.
  final made = <Category>[];

  /// Every category of the book and of this file, by name, the book's
  /// first where two share one: found at once, not line by line.
  final Map<String, Category> _byName;

  /// The category named [name] for income or spending, added when the
  /// book has none; a name the other side uses goes to 其他, and a name of
  /// those the app books under by itself to the one standing for it
  /// ([standingName]), which is that category under another name.
  String named(String name, {required bool income}) {
    final other = _standing[income ? otherIncomeCategory : feeCategory]!;
    if (name.isEmpty) return other;
    if (_byName[name] ?? _inOtherCapitals(name) case final c?) {
      return c.income == income ? c.name : other;
    }
    if (_standing[name] case final standing? when standing != name) {
      return bookedNames[name] == income ? standing : other;
    }
    // A name the book keeps for itself is not made a category.
    if (!_book.isCategoryNameFree(name)) return other;
    final count = _book.categories.length + made.length;
    final added = Category(
      name,
      income ? 'income' : 'other',
      nextCategoryColor(count),
      income: income,
    );
    made.add(added);
    _byName[name] = added;
    return name;
  }

  /// The category a fee said to be spending under [name] is kept with
  /// ([Entry.feeAs]), added when the book has none; null for the one every
  /// fee with none of its own goes under.
  String? ofFee(String name) {
    final plain = _standing[feeCategory]!;
    if (name == plain || name == feeCategory) return null;
    final under = named(name, income: false);
    return under == plain ? null : under;
  }

  /// The category whose name is [name] but for its capitals: CoffeeT and
  /// coffeet are one.
  Category? _inOtherCapitals(String name) {
    final lower = name.toLowerCase();
    for (final MapEntry(:key, :value) in _byName.entries) {
      if (key.toLowerCase() == lower) return _byName[name] = value;
    }
    return null;
  }
}
