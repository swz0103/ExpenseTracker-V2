import 'package:ledger_entries/rules.dart' show isUnder;

import '../cache/topic.dart';
import '../models/models.dart';
import '../persistence/write_batch.dart';
import '../persistence/unit_of_work.dart';
import '../repositories/budget_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/recurring_repository.dart';
import '../repositories/trash_repository.dart';
import 'command_context.dart';
import 'command_exceptions.dart';
import 'fee_filing.dart';
import 'undo.dart';

/// Writes the categories: adding, changing, ordering and merging them; a
/// new name or a merge reaches every entry, budget and recurring item.
final class CategoryCommands {
  CategoryCommands({
    required this._context,
    required CategoryRepository categoryRepository,
    required EntryRepository entryRepository,
    required TrashRepository trashRepository,
    required RecurringRepository recurringRepository,
    required BudgetRepository budgetRepository,
  }) : _categories = categoryRepository,
       _entries = entryRepository,
       _trash = trashRepository,
       _recurring = recurringRepository,
       _budgets = budgetRepository,
       _fees = FeeFiling(entryRepository, trashRepository, categoryRepository);

  final CommandContext _context;
  final CategoryRepository _categories;
  final EntryRepository _entries;
  final TrashRepository _trash;
  final RecurringRepository _recurring;
  final BudgetRepository _budgets;
  final FeeFiling _fees;

  /// Puts the categories of [names] in that order, as dragged on 分類;
  /// the others keep their places after them.
  void placeCategories(List<String> names) {
    final moved = _categories.place(names);
    if (moved.isEmpty) return;
    _context.changed(const {Topic.categories});
    _context.keep(WriteBatch(categories: moved));
  }

  /// Leaves the spending categories of [names], and no others, out of the
  /// whole budget ([Category.outsideBudget]).
  void leaveOutOfBudget(Set<String> names) {
    final changed = _categories.leaveOutOfBudget(names);
    if (changed.isEmpty) return;
    _context.changed(const {Topic.categories, Topic.budgets});
    _context.keep(WriteBatch(categories: changed));
  }

  /// Keeps what the categories [ids] were found to stand for as the book
  /// opened (`renamedStarters`), once the person was told: their rows alone.
  void keepStanding(Set<String> ids) {
    final found = [
      for (final c in _categories.all)
        if (ids.contains(c.id)) c,
    ];
    if (found.isNotEmpty) _context.keep(WriteBatch(categories: found));
  }

  /// Adds [category]; false, told as [NameTaken], when its name is taken
  /// or one the book keeps for itself.
  bool addCategory(Category category) {
    if (!_categories.isNameFree(category.name)) {
      _context.problem.value = const NameTaken();
      return false;
    }
    category = CategoryRepository.trimmed(category);
    final moved = _fees.across(() => _categories.add(category));
    _context.changed(moved ? Topic.all : const {Topic.categories});
    _context.keep(WriteBatch(categories: [category]));
    return true;
  }

  /// Gives the category [from] the name [to] everywhere, and registers
  /// with [unit] the category that stood for [from] until now and the
  /// entries whose record the name changes: their category
  /// is kept by its id, but a reconciliation told by the old name is
  /// marked from now on (`Entry.withCategory`).
  void _renameCategory(String from, String to, UnitOfWork unit) {
    if (from == to || to.isEmpty) return;
    unit.registerAllDirty(_categories.rename(from, to));
    final book = EntryImages();
    final trash = EntryImages();
    for (final record in _moveUses(from, to, book: book, trash: trash)) {
      final (images, entry) = switch (record) {
        Entry e => (book, e),
        Trashed t => (trash, t.entry),
        _ => (book, null),
      };
      if (entry == null) continue;
      if (images.back(entry)?.mark != entry.mark) unit.registerDirty(record);
    }
    _budgets.rename(from, to);
  }

  /// Puts the entries, the deleted entries and the recurring items of
  /// category [from] in [to]: what comes back from 最近刪除 fits the book
  /// as it is now, not as it was.
  ///
  /// Returns what changed; each entry is noted in [book], each deleted
  /// one in [trash], as it was before.
  List<Object> _moveUses(
    String from,
    String to, {
    required EntryImages book,
    required EntryImages trash,
  }) {
    Entry? moved(Entry e) =>
        e.category == from ||
            e.parts.any((p) => p.$1 == from) ||
            e.feeAs == from
        ? e.withCategory(to, from: from)
        : null;
    return [
      ..._entries.changeAll(book.noting(moved)),
      ..._trash.changeEntries(trash.noting(moved)),
      ..._recurring.renameCategory(from, to),
    ];
  }

  /// Changes a category's place, name, mark, colour or archive state; a
  /// new name reaches every entry, budget and recurring item that uses it.
  void updateCategory(String name, Category next) {
    if (_categories.all.every((c) => c.name != name)) return;
    if (!_categories.isNameFree(next.name, except: name)) {
      _context.problem.value = const NameTaken();
      return;
    }
    next = CategoryRepository.trimmed(next);
    final renamed = next.name != name;
    final unit = UnitOfWork();
    if (renamed) _fees.across(() => _renameCategory(name, next.name, unit));
    // Whatever the edit built, it is still the category it was, in the
    // place it was dragged to.
    final kept = _categories.replace(renamed ? next.name : name, next)!;
    _context.changed(Topic.all);
    // Records are kept under the category's id, so a new name is one row.
    unit.registerDirty(kept);
    _context.keep(unit.batch);
  }

  /// Archives the category [name], or brings it back when [archived] is
  /// false; the [Undo] sets it as it was. Null when there is none
  /// or it already is so.
  Undo? setArchived(String name, {required bool archived}) {
    final before = _categories.all.where((c) => c.name == name).firstOrNull;
    if (before == null || before.archived == archived) return null;
    updateCategory(name, before.copyWith(archived: archived));
    return () {
      final now = _categories.all.where((c) => c.id == before.id).firstOrNull;
      if (now == null || now.archived != archived) return;
      updateCategory(now.name, now.copyWith(archived: !archived));
    };
  }

  /// Moves everything in [from] to [into] and removes [from]: its
  /// entries, deleted entries and recurring items; its budget, added to
  /// the budget of [into] (the limits summed, [into]'s settings kept, the
  /// earlier start of the two) or moved to it; its subcategories,
  /// now under [into]. A subcategory merged into a category it sits under
  /// adds no limit: [into]'s budget already counts its spending. Refused, with
  /// nothing changed, when either is not a category, both are the same,
  /// they are on different sides (spending and income), [into] is
  /// archived, or [into] sits under [from]. A merge can be undone
  /// ([Merged.undo]).
  CategoryMerge mergeCategory(String from, String into) {
    Category? named(String name) {
      for (final c in _categories.all) {
        if (c.name == name) return c;
      }
      return null;
    }

    final source = named(from);
    final target = named(into);
    final refusal = switch ((source, target)) {
      (null, _) || (_, null) => MergeRefusal.missing,
      _ when from == into => MergeRefusal.same,
      (final s?, final t?) when s.income != t.income => MergeRefusal.otherSide,
      (_, final t?) when t.archived => MergeRefusal.archived,
      _ when isUnder(into, from, (n) => _categories.byName(n).parent) =>
        MergeRefusal.intoOwnSubcategory,
      _ => null,
    };
    if (refusal != null) return MergeRefused(refusal);
    // What the merge changes, as it was, for its undo.
    final categories = (
      from: source!,
      into: target!,
      parent: switch (source.parent) {
        final name? => named(name)?.id,
        null => null,
      },
      under: {
        for (final c in _categories.all)
          if (c.parent == from) c.id,
      },
      heir: _categories.follow(into),
      stood: _categories.standingFor(from)?.id,
    );
    final budgets = _budgets.all;
    final items = [
      for (final r in _recurring.all)
        if (r.category == from) r,
    ];
    final book = EntryImages();
    final trash = EntryImages();
    final unit = UnitOfWork();
    unit.registerAllDirty(_moveUses(from, into, book: book, trash: trash));
    final budget = _budgets.all.where((b) => b.category == from).firstOrNull;
    if (budget != null) {
      _budgets.remove(from);
      unit.registerDeleted(Collection.budget, from);
      final kept = _budgets.all.where((b) => b.category == into).firstOrNull;
      final within = isUnder(from, into, (n) => _categories.byName(n).parent);
      final merged = kept == null
          ? budget.renamed(into)
          : kept.mergedWith(budget, within: within);
      _budgets.put(merged);
      unit.registerDirty(merged);
    }
    _fees.across(() {
      final (:removed, :freed, :stood) = _categories.removeMerged(
        from,
        into: into,
      );
      unit.registerDeleted(Collection.category, removed!.id);
      unit.registerAllDirty([...stood, ...freed]);
    });
    final after = _budgets.all;
    _context.changed(Topic.all);
    _context.keep(unit.batch);
    return Merged(
      () => _unmerge(
        categories,
        budgets: (before: budgets, after: after),
        items: items,
        book: book,
        trash: trash,
      ),
    );
  }

  /// Puts back what a merge changed of [categories]: the one merged
  /// (`from`), under its `parent` of then, by id, and with those that
  /// were `under` it; the budgets as they were, and the entries and
  /// deleted entries moved, those changed again since (budgets too) left
  /// as they are; and the recurring items still on the category it was
  /// merged into, with what was changed of them since.
  /// Nothing when its name is a category's again (made anew since).
  void _unmerge(
    ({
      Category from,
      Category into,
      String? parent,
      Set<String> under,
      String Function() heir,
      String? stood,
    })
    categories, {
    required ({List<Budget> before, List<Budget> after}) budgets,
    required List<Recurring> items,
    required EntryImages book,
    required EntryImages trash,
  }) {
    final Category(name: from) = categories.from;
    Category? now(String? id) =>
        _categories.all.where((c) => c.id == id).firstOrNull;
    if (_categories.all.any((c) => c.name == from)) return;
    final into = now(categories.into.id)?.name ?? categories.into.name;
    final unit = UnitOfWork();
    unit.registerAllDirty(_entries.changeAll(book.back));
    unit.registerAllDirty(_trash.changeEntries(trash.back));
    final back = [
      for (final r in items)
        if (_recurring.byId(r.id) case final item? when item.category == into)
          item.copyWith(category: from),
    ];
    _recurring.replaceExisting(back);
    unit.registerAllDirty(back);
    final (:put, :dropped) = _budgets.restore(budgets.before, budgets.after, {
      from,
      into,
    });
    unit.registerAllDirty(put);
    for (final key in dropped) {
      unit.registerDeleted(Collection.budget, key);
    }
    // The category back in its place, and those under it under it again
    // where the merge left them; any other change of the categories since
    // is kept.
    for (final c in _categories.all) {
      if (!categories.under.contains(c.id) || c.parent != into) continue;
      final again = c.copyWith(parent: from);
      _categories.update(again);
      unit.registerDirty(again);
    }
    final parent = now(categories.parent)?.name;
    final loops =
        parent != null &&
        isUnder(parent, from, (n) => _categories.byName(n).parent);
    final restored = parent == null || loops
        ? categories.from.copyWith(clearParent: true)
        : categories.from.copyWith(parent: parent);
    _fees.across(
      () => _standAgain(
        restored,
        unit,
        heir: _categories.byName(categories.heir()).id,
        stood: categories.stood,
      ),
    );
    _context.changed(Topic.all);
    _context.keep(unit.putBack);
  }

  /// Puts [restored], a category merged away, back, standing for what it
  /// stood for then: taken again from the category [heir], which the merge
  /// gave it to, as its own name is given back to the one that [stood] for
  /// it beside it. A name another category stands for since is that one's.
  void _standAgain(
    Category restored,
    UnitOfWork unit, {
    required String heir,
    required String? stood,
  }) {
    final own = CategoryRepository.bookedOf(restored);
    final given = _categories.unstand(heir, [...restored.standsFor, ...own]);
    unit.registerAllDirty([?given]);
    bool free(String name) => _categories.standingFor(name) == null;
    final back = restored.copyWith(
      standsFor: [...restored.standsFor.where(free)],
    );
    _categories.putBack(back);
    unit.registerDirty(back);
    if (stood != null && own.any(free)) {
      unit.registerAllDirty(_categories.stand(stood, own));
    }
  }
}

/// What [CategoryCommands.mergeCategory] did.
sealed class CategoryMerge {
  const CategoryMerge();
}

/// Merged: everything of the one category is the other's, until [undo]
/// puts it back.
final class Merged extends CategoryMerge {
  const Merged(this.undo);

  final Undo undo;
}

/// Not merged, and nothing changed, for [reason].
final class MergeRefused extends CategoryMerge {
  const MergeRefused(this.reason);

  final MergeRefusal reason;
}

/// Why two categories are not merged.
enum MergeRefusal {
  /// One of them is not a category the book keeps.
  missing,

  /// They are the same category.
  same,

  /// One is spending's, the other income's.
  otherSide,

  /// The one merged into is archived.
  archived,

  /// The one merged into sits under the one merged.
  intoOwnSubcategory,
}
