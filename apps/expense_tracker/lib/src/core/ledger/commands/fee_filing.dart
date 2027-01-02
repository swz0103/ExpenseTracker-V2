import '../models/models.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/trash_repository.dart';

/// Keeps the fees with no category of their own under the category that
/// stands for 其他支出 now ([Entry.feeUnder]) as the categories change.
///
/// Such a fee is kept with no category, so an app before
/// [Category.standsFor] reads it as it did, and goes where the book has
/// 其他支出 today. Each entry carries the name only so that whatever adds
/// spending up finds it in one place; nothing of it is written.
final class FeeFiling {
  FeeFiling(this._entries, this._trash, this._categories);

  final EntryRepository _entries;
  final TrashRepository _trash;
  final CategoryRepository _categories;

  /// The entry each was before its fee alone was put elsewhere.
  static final _was = Expando<Entry>();

  /// Does [change], a change of the categories, and puts the fees, kept and
  /// in the trash, where they go after it; whether they went elsewhere.
  bool across(void Function() change) {
    final was = _categories.standing(feeCategory);
    change();
    if (_categories.standing(feeCategory) == was) return false;
    _entries.changeAll(_filed);
    _trash.changeEntries(_filed);
    return true;
  }

  Entry? _filed(Entry e) {
    final next = e.filed(_categories.standing);
    if (identical(next, e)) return null;
    _was[next] = _was[e] ?? e;
    return next;
  }

  /// Whether [now] is [was], as written then: nothing of it changed since
  /// but where its fee goes.
  static bool same(Entry was, Entry now) =>
      identical(_was[was] ?? was, _was[now] ?? now);
}
