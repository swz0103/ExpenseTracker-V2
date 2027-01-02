import '../cache/topic.dart';
import '../models/models.dart';
import '../persistence/write_batch.dart';
import '../persistence/unit_of_work.dart';
import '../repositories/account_repository.dart';
import '../repositories/budget_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/recurring_repository.dart';
import '../repositories/trash_repository.dart';
import '../services/entry_query_service.dart';
import '../services/entry_validator.dart';
import 'command_context.dart';
import 'entry_bookkeeping.dart';
import 'fee_filing.dart';
import 'held_notices.dart';
import 'undo.dart';

/// Changes across many entries at once: a category or an account for
/// those picked, and a tag or a merchant renamed everywhere, each one
/// change with its undo. Reached through `EntryCommands`.
final class EntryBulkEdits {
  EntryBulkEdits({
    required this._context,
    required this._told,
    required this._book,
    required this._replaceAll,
    required this._entries,
    required this._accounts,
    required this._categories,
    required this._budgets,
    required this._recurring,
    required this._trash,
    required this._entryQueries,
    required this._validator,
  });

  final CommandContext _context;
  final HeldNotices _told;
  final EntryBookkeeping _book;

  /// `EntryCommands.replaceAll`: the entries changed, as one change; each
  /// as it was and as it is kept now.
  final List<(Entry, Entry)> Function(List<Entry> entries) _replaceAll;
  final EntryRepository _entries;
  final AccountRepository _accounts;
  final CategoryRepository _categories;
  final BudgetRepository _budgets;
  final RecurringRepository _recurring;
  final TrashRepository _trash;
  final EntryQueryService _entryQueries;
  final EntryValidator _validator;
  late final _fees = FeeFiling(_entries, _trash, _categories);

  /// Puts the spending or income among [entries] under [name], and the
  /// refunds of that spending with it. Splits, refunds, entries of
  /// the other kind and those the ledger would refuse (kept by an older
  /// version, before a rule) keep their own.
  BulkChange recategorize(Iterable<Entry> entries, String name) {
    final income = _categories.byName(name).income;
    final changed = [
      for (final e in entries)
        if (EntryBookkeeping.plain(e) &&
            e.parts.isEmpty &&
            e.category != name &&
            (e.type == EntryType.income) == income &&
            _validator.validate(e.withCategory(name), replacing: e) == null)
          e.withCategory(name),
    ];
    return (changed: changed.length, undo: _put(changed));
  }

  /// Moves the spending and income among [entries] to [id], an account in
  /// the same currency, and the refunds of that spending that went back
  /// where it was paid with it. Entries the ledger would refuse
  /// there, such as instalment purchases off a card, stay where they are.
  /// Counted is how many of [entries] moved, as a list counts what was
  /// picked: not the transfers moved along with a spending.
  BulkChange moveToAccount(Iterable<Entry> entries, String id) {
    final moved = <Entry>[];
    var picked = 0;
    for (final e in [...entries]) {
      final group = _onAccount(e, id);
      if (group.isEmpty) continue;
      moved.addAll(group);
      picked++;
    }
    return (changed: picked, undo: _put(moved));
  }

  /// Puts [changed] in place of the entries of the same ids, and how to
  /// take that back. A spending and its refunds go back together or not at
  /// all, and one whose account is gone since stays where it is.
  Undo _put(List<Entry> changed) {
    final put = _replaceAll(changed);
    final under = {
      for (final (was, _) in put)
        was.category: _categories.follow(was.category),
    };
    final accounts = {
      for (final (was, _) in put)
        if (_accounts.contains(was.account)) was.account,
    };
    return () {
      final back = <String, Entry>{
        for (final (was, now) in put)
          if (identical(_entries.byId(now.id), now) &&
              (!accounts.contains(was.account) ||
                  _accounts.contains(was.account)))
            was.id: switch (under[was.category]!()) {
              final name when name != was.category => was.withCategory(name),
              _ => was,
            },
      };
      final ids = {for (final (was, _) in put) was.id};
      back.removeWhere((_, e) {
        final of = e.refundOf;
        return of != null && ids.contains(of) && !back.containsKey(of);
      });
      if (back.isEmpty) return;
      for (final e in _book.withRefunds([...back.values]).$1) {
        back[e.id] = e;
      }
      final unit = UnitOfWork()
        ..registerAllDirty(_entries.changeAll((e) => back[e.id]));
      _told.changed(const {Topic.entries});
      _context.keep(unit.batch);
    };
  }

  /// Whether [moveToAccount] would move any of [entries] to [id]: else it
  /// is not offered.
  bool movesToAccount(Iterable<Entry> entries, String id) =>
      entries.any((e) => _onAccount(e, id).isNotEmpty);

  /// [e] on the account [id], with what was paid in it for others from the
  /// same account; nothing when it cannot be there.
  List<Entry> _onAccount(Entry e, String id) {
    if (!EntryBookkeeping.plain(e) || e.account == id) return const [];
    if (_accounts.resolve(e.account).currency !=
        _accounts.resolve(id).currency) {
      return const [];
    }
    final group = [
      (e, e.withAccount(id)),
      for (final m in _entryQueries.groupOf(e))
        if (m.type == EntryType.transfer && m.account == e.account)
          (m, m.withAccount(id)),
    ];
    return group.any((g) => _book.refusals(g.$2, replacing: g.$1) != null)
        ? const []
        : [for (final (_, next) in group) next];
  }

  /// Renames or merges a tag across every entry; an empty [to] removes it.
  /// The [Undo] puts back the entries and the budgets as they were,
  /// those changed again since left as they are.
  Undo renameTag(String from, String to) {
    final budgets = _budgets.all;
    final book = EntryImages();
    final trash = EntryImages();
    final unit = UnitOfWork();
    if (to.isEmpty) {
      if (_budgets.remove('#$from')) {
        unit.registerDeleted(Collection.budget, '#$from');
      }
    } else {
      final (:removed, :moved) = _budgets.rename('#$from', '#$to');
      if (removed) unit.registerDeleted(Collection.budget, '#$from');
      if (moved != null) unit.registerDirty(moved);
    }
    // In place, so the order written stays and with it the cover (the
    // first tag of the latest entry); merged into one there, once, where
    // first.
    Entry? retagged(Entry e) => e.tags.contains(from)
        ? e.withLabels(
            tags: {
              for (final t in e.tags)
                if (t != from) t else if (to.isNotEmpty) to,
            }.toList(),
          )
        : null;
    unit.registerAllDirty(_entries.changeAll(book.noting(retagged)));
    unit.registerAllDirty(_trash.changeEntries(trash.noting(retagged)));
    final after = _budgets.all;
    _told.changed(Topic.all);
    _context.keep(unit.batch);
    return () {
      final back = UnitOfWork();
      final (:put, :dropped) = _budgets.restore(budgets, after, {
        '#$from',
        if (to.isNotEmpty) '#$to',
      });
      back.registerAllDirty(put);
      for (final key in dropped) {
        back.registerDeleted(Collection.budget, key);
      }
      _putBack(back, book, trash);
    };
  }

  /// Puts the entries [book] and [trash] noted back as they were, with
  /// what [unit] holds, as one change.
  void _putBack(UnitOfWork unit, EntryImages book, EntryImages trash) {
    unit.registerAllDirty(_entries.changeAll(book.back));
    unit.registerAllDirty(_trash.changeEntries(trash.back));
    _told.changed(Topic.all);
    _context.keep(unit.putBack);
  }

  /// Renames or merges a merchant across every entry, and the recurring
  /// items that book it, so the next booking writes the new name; an
  /// empty [to] clears it. The [Undo] puts back the entries and the
  /// recurring items as they were.
  Undo renameMerchant(String from, String to) {
    final book = EntryImages();
    final trash = EntryImages();
    final unit = UnitOfWork();
    Entry? renamed(Entry e) =>
        e.merchant == from ? e.withLabels(merchant: to) : null;
    unit.registerAllDirty(_entries.changeAll(book.noting(renamed)));
    unit.registerAllDirty(_trash.changeEntries(trash.noting(renamed)));
    final before = [
      for (final r in _recurring.all)
        if (r.merchant == from) r,
    ];
    final items = [for (final r in before) r.copyWith(merchant: to)];
    _recurring.replaceExisting(items);
    unit.registerAllDirty(items);
    _told.changed(Topic.all);
    _context.keep(unit.batch);
    return () {
      final back = [
        for (final (i, r) in before.indexed)
          if (identical(_recurring.byId(r.id), items[i])) r,
      ];
      _recurring.replaceExisting(back);
      _putBack(UnitOfWork()..registerAllDirty(back), book, trash);
    };
  }

  /// Marks the entry of each of [marking]'s ids as booked from a line
  /// read as spending: only the mark, on the entry as
  /// the book holds it now, not as it was read; one
  /// already marked is left. Each marked, with what it replaced.
  List<(Entry, Entry)> mark(List<Entry> marking) => [
    for (final e in marking)
      if (_entries.indexWhere((x) => x.id == e.id) case final i
          when i >= 0 && _entries[i].mark == null)
        (
          _entries[i],
          _entries[i] = _entries[i].withLinks(
            group: _entries[i].group,
            recurring: _entries[i].recurring,
            mark: EntryMark.readAsSpending,
            dayTrade: _entries[i].dayTrade,
          ),
        ),
  ];

  /// Puts back what [mark] replaced, where the book still holds the
  /// entry as marked; how many still marked it leaves, changed since (one
  /// taken away since is in the trash with its mark, and leaves with it).
  int unmark(List<(Entry, Entry)> marked) {
    final back = UnitOfWork();
    var stayed = 0;
    for (final (was, now) in marked) {
      final i = _entries.indexWhere((x) => x.id == now.id);
      if (i >= 0) {
        if (!identical(_entries[i], now)) {
          stayed++;
          continue;
        }
        _entries[i] = was;
        back.registerDirty(was);
        continue;
      }
      // Deleted since: unmarked in the trash too, so a restore brings it
      // back as it was; one changed there is told.
      final trashed = _trash.changeEntries(
        (e) => identical(e, now) ? was : null,
      );
      if (trashed.isNotEmpty) {
        back.registerAllDirty(trashed);
      } else if (_trash.all.any((t) => t.entry.id == now.id)) {
        stayed++;
      }
    }
    if (!back.isEmpty) {
      _told.changed(const {Topic.entries});
      _context.keep(back.batch);
    }
    return stayed;
  }

  /// Takes away those of [accounts] and [categories] that nothing in the
  /// book names: no entry, kept or in the trash, its fee's category too,
  /// no recurring item, no budget and no category left under one. A
  /// category given another name since is the person's, and stays; so does
  /// one standing for a name ([Category.standsFor]), merged into since.
  void dropUnnamed(List<Account> accounts, List<Category> categories) {
    if (accounts.isEmpty && categories.isEmpty) return;
    final named = <String>{};
    void note(Entry e) => named.addAll([
      e.account,
      ?e.to,
      e.category,
      ?e.feeAs,
      for (final (name, _) in e.parts) name,
    ]);
    // Exception to as-of-today: an entry of any day may name them.
    _entries.all.forEach(note);
    for (final t in _trash.all) {
      note(t.entry);
    }
    for (final r in _recurring.all) {
      named.addAll([r.account, r.category]);
    }
    for (final b in _budgets.all) {
      named.add(b.category);
    }
    final dropped = <(Collection, String)>[];
    for (final a in accounts) {
      if (named.contains(a.id) || _accounts.remove(a.id) == null) continue;
      dropped.add((Collection.account, a.id));
    }
    final unused = {
      for (final c in categories)
        if (!named.contains(c.name)) c.id: c.name,
    };
    // Those under another first, so it is free once they are gone.
    for (var again = true; again;) {
      again = false;
      for (final c in _categories.all) {
        if (unused[c.id] != c.name || c.standsFor.isNotEmpty) continue;
        if (_categories.all.any((o) => o.parent == c.name)) continue;
        _fees.across(() => _categories.removeMerged(c.name));
        dropped.add((Collection.category, c.id));
        again = true;
      }
    }
    if (dropped.isEmpty) return;
    _told.changed(Topic.all);
    _context.keep(WriteBatch(dropped: dropped));
  }
}
