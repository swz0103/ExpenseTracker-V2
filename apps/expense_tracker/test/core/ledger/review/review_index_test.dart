import 'dart:math';

import 'package:expense_tracker/src/app/review_list.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/repositories/book_settings_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/account_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/category_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/entry_repository.dart';
import 'package:expense_tracker/src/core/ledger/review/review_index.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../scenarios/ledger/review/awkward_book.dart';
import '../../../support/whole_book_review.dart';

/// The records 待檢查紀錄 lists, and the count 更多
/// shows, are kept change by change, never read off the whole book again
/// for a save. Whatever the changes, they stay what reading the whole
/// book gives: checked after each of many random changes.
void main() {
  /// The accounts an entry may name: the book's, one it does not keep,
  /// and 找不到的帳戶.
  const named = [
    'bank',
    'cash',
    'usd',
    'jpy',
    'card',
    'loan',
    'closed',
    missingAccountId,
  ];
  const categories = ['飲食', '居家', '薪水', '股息收入', '不存在'];

  Entry anEntry(Random r, String id) {
    final type = EntryType.values[r.nextInt(EntryType.values.length)];
    final trade =
        type == EntryType.buy ||
        type == EntryType.sell ||
        type == EntryType.dividend;
    final amount = 2 + r.nextInt(5000);
    // A split whose part names a category its own does not.
    final split = type == EntryType.expense && r.nextInt(5) == 0;
    return entry(
      id,
      day(1 + r.nextInt(10), 1 + r.nextInt(28)),
      type,
      amount,
      named[r.nextInt(named.length)],
      category: split ? '居家' : categories[r.nextInt(categories.length)],
      parts: split ? [('其他支出', 1), ('居家', amount - 1)] : const [],
      to: type == EntryType.transfer ? named[r.nextInt(named.length)] : null,
      holding: trade && r.nextBool() ? '0050' : null,
      shares: trade ? 1 + r.nextInt(10) : 0,
      fee: r.nextInt(3) == 0 ? 1 + r.nextInt(30) : 0,
      installments: r.nextInt(4) == 0 ? 3 : 0,
      home: r.nextBool() ? 1 + r.nextInt(9000) : null,
      received: r.nextBool() ? 1 + r.nextInt(9000) : null,
    );
  }

  test('the records listed, and those on 找不到的帳戶, stay what the whole '
      'book gives across random changes', () {
    for (final seed in [1, 2, 3, 4, 5]) {
      final r = Random(seed);
      var n = 0;
      String newId() => 'e${n++}';
      final entries = EntryRepository([
        ...oldShapes,
        for (var i = 0; i < 200; i++) anEntry(r, newId()),
      ]);
      final accounts = AccountRepository(awkwardAccounts);
      final cats = CategoryRepository(awkwardCategories());
      var leftOut = <String>[];
      final index = ReviewIndex(
        entries: entries,
        accounts: accounts,
        categories: cats,
        leftOut: () => leftOut,
      );
      entries.changes.follower = index;

      void same(String step) {
        final whole = recordsNeedingReview(
          entries: entries.all,
          accounts: accounts.all,
          categories: cats.all,
          leftOut: leftOut,
        );
        expect(index.records, whole, reason: 'seed $seed, $step');
        List<String> loose(NamesUsed used) => [
          for (final c in looseCategoriesOf(
            used: used,
            categories: cats.all,
            recurring: const [],
            budgets: const [],
          ))
            '${c.name} ${c.income} ${c.entries} ${c.fees}',
        ];
        final counted = NamesUsed();
        for (final e in entries.all) {
          counted.count(e, 1);
        }
        expect(
          loose(index.namesUsed),
          loose(counted),
          reason: 'seed $seed, $step',
        );
        expect(
          [for (final e in index.moved) e.id],
          [
            for (final e in entries.all)
              if (e.account == missingAccountId || e.to == missingAccountId)
                e.id,
          ],
          reason: 'seed $seed, $step',
        );
      }

      same('opened');
      expect(index.builds, 1);
      // Whether every entry is to be mapped again at the next ask: the
      // rules changed, the entries were put in place whole, or a book so
      // small that following its changes may cost more than mapping it.
      var whole = false;
      var builds = index.builds;
      for (var step = 0; step < 400; step++) {
        final size = entries.length;
        if (size < 150) whole = true;
        final what = r.nextInt(100);
        final String did;
        if (what < 25 || size == 0) {
          entries.add(anEntry(r, newId()));
          did = 'add';
        } else if (what < 45) {
          final i = r.nextInt(size);
          entries[i] = anEntry(r, entries[i].id);
          did = 'replace';
        } else if (what < 60) {
          entries.removeAt(r.nextInt(size));
          did = 'remove';
        } else if (what < 66) {
          final gone = entries.removeAt(r.nextInt(size));
          entries.restoreAt(gone, entries.orderOf(gone.id));
          did = 'undo';
        } else if (what < 70) {
          entries.insert(r.nextInt(size + 1), anEntry(r, newId()));
          // With no place left between its neighbours, not followed.
          whole = true;
          did = 'insert';
        } else if (what < 74) {
          entries.removeWhere((e) => r.nextInt(40) == 0);
          did = 'removeWhere';
        } else if (what < 78) {
          entries.changeAll(
            (e) => r.nextInt(20) == 0 ? anEntry(r, e.id) : null,
          );
          did = 'changeAll';
        } else if (what < 80) {
          // Many at once: not followed by the entries' own indexes.
          entries.addAll([for (var i = 0; i < 70; i++) anEntry(r, newId())]);
          whole = true;
          did = 'addAll';
        } else if (what < 86) {
          leftOut = [
            for (final e in entries.all)
              if (r.nextInt(30) == 0) e.id,
          ];
          did = 'leftOut';
        } else if (what < 88) {
          // An account comes or goes: the entries naming it are mapped
          // again, not every entry.
          if (accounts.contains('closed')) {
            accounts.remove('closed');
          } else {
            accounts.add(const Account('closed', '舊帳戶', AccountKind.bank, 0));
          }
          did = 'account';
        } else if (what < 90) {
          final usd = accounts.byId('usd')!;
          accounts.replace(
            Account(
              'usd',
              usd.name,
              AccountKind.bank,
              usd.opening,
              currency: usd.currency == 'USD' ? 'TWD' : 'USD',
            ),
          );
          did = 'currency';
        } else if (what < 91) {
          final card = accounts.byId('card')!;
          accounts.replace(
            card.copyWith(
              kind: card.kind == AccountKind.card
                  ? AccountKind.bank
                  : AccountKind.card,
            ),
          );
          did = 'kind';
        } else if (what < 92) {
          // What no shape rests on: a name, archived.
          final a = accounts.all[r.nextInt(accounts.all.length)];
          accounts.replace(
            a.copyWith(name: '${a.name}改', archived: !a.archived),
          );
          did = 'rename';
        } else if (what < 94) {
          if (cats.all.any((c) => c.name == '不存在')) {
            cats.removeMerged('不存在');
          } else {
            cats.add(Category('不存在', 'other', 0xFF000000, income: true));
          }
          did = 'category';
        } else if (what < 95) {
          // A name moves to the other side, or is on both, then on one
          // again: a part's, a fee's.
          final name = r.nextBool() ? '飲食' : '其他支出';
          final both = cats.all.where((c) => c.name == name).length > 1;
          cats.replaceWith(
            CategoryRepository([
              for (final c in cats.all)
                if (c.name != name)
                  c
                else if (!both)
                  Category(
                    c.name,
                    c.icon,
                    c.color,
                    income: !c.income,
                    id: c.id,
                  ),
              if (!both && r.nextBool())
                Category(name, 'food', 0xFF000000, income: true),
            ]),
          );
          did = 'side';
        } else if (what < 96) {
          if (cats.all.any((c) => c.name == '居家')) {
            cats.rename('居家', '居家用品');
          } else {
            cats.rename('居家用品', '居家');
          }
          did = 'categoryRename';
        } else if (what < 97) {
          final pay = cats.byName('薪水');
          cats.replace(
            '薪水',
            Category('薪水', pay.icon, r.nextInt(0xFFFFFF), income: true),
          );
          did = 'colour';
        } else if (what < 98) {
          entries.replaceWith(
            EntryRepository([
              for (var i = 0; i < 200; i++) anEntry(r, newId()),
            ]),
          );
          whole = true;
          did = 'replaceWith';
        } else {
          entries.clear();
          whole = true;
          did = 'clear';
        }
        // Asked after most changes, as 更多 is; after some, only later.
        if (r.nextInt(4) != 0) {
          same('$step: $did');
          if (!whole) {
            expect(index.builds, builds, reason: 'seed $seed, $step: $did');
          } else {
            expect(index.builds, lessThanOrEqualTo(builds + 1));
          }
          builds = index.builds;
          whole = false;
          // A record of no old shape, on no account missing, saved and
          // taken away: the answers are those given before, the very
          // lists, and still the whole book's.
          if (r.nextBool()) {
            final records = index.records;
            final moved = index.moved;
            final plain = entry(
              newId(),
              day(1 + r.nextInt(10), 1 + r.nextInt(28)),
              EntryType.expense,
              1 + r.nextInt(5000),
              'bank',
              // Never on the income side, whatever the steps above did.
              category: '居家',
            );
            entries.add(plain);
            expect(identical(index.records, records), isTrue);
            expect(identical(index.moved, moved), isTrue);
            same('$step: plain saved');
            if (r.nextBool()) {
              entries.remove(plain);
              expect(identical(index.records, records), isTrue);
              same('$step: plain taken away');
            }
            expect(index.builds, builds, reason: 'seed $seed, $step: plain');
          }
        }
      }
      same('last');
    }
  });

  test('followed changes past the size of the book are mapped again '
      'whole, and nothing is followed before the first ask', () {
    final entries = EntryRepository(oldShapes);
    final index = ReviewIndex(
      entries: entries,
      accounts: AccountRepository(awkwardAccounts),
      categories: CategoryRepository(awkwardCategories()),
      leftOut: () => const [],
    );
    entries.changes.follower = index;
    entries.add(entry('a', day(9, 1), EntryType.expense, 1, 'closed'));
    expect(index.builds, 0);
    expect(index.records.length, oldShapes.length);
    expect(index.builds, 1);
    for (var i = 0; i < 100; i++) {
      final e = entry('b$i', day(9, 1), EntryType.expense, 1, 'closed');
      entries
        ..add(e)
        ..remove(e);
    }
    expect(index.records.length, oldShapes.length);
    expect(index.builds, 2);
  });

  /// A book of [count] plain entries over the awkward accounts, with
  /// the old shapes among them, and its index asked once.
  (EntryRepository, AccountRepository, CategoryRepository, ReviewIndex) indexed(
    int count,
  ) {
    final r = Random(11);
    final entries = EntryRepository([
      ...oldShapes,
      for (var i = 0; i < count; i++)
        entry(
          'p$i',
          day(1 + r.nextInt(10), 1 + r.nextInt(28)),
          EntryType.expense,
          1 + r.nextInt(5000),
          ['bank', 'cash', 'usd'][i % 3],
          category: ['飲食', '居家'][i % 2],
          home: 100,
        ),
    ]);
    final accounts = AccountRepository(awkwardAccounts);
    final cats = CategoryRepository(awkwardCategories());
    final index = ReviewIndex(
      entries: entries,
      accounts: accounts,
      categories: cats,
      leftOut: () => const [],
    );
    entries.changes.follower = index;
    return (entries, accounts, cats, index);
  }

  void sameAsWhole(
    EntryRepository entries,
    AccountRepository accounts,
    CategoryRepository cats,
    ReviewIndex index,
  ) => expect(
    index.records,
    recordsNeedingReview(
      entries: entries.all,
      accounts: accounts.all,
      categories: cats.all,
    ),
  );

  test('a category added or an account renamed maps no entry again; one '
      'changed in what shapes rest on maps only its own', () {
    final (entries, accounts, cats, index) = indexed(6000);
    index.records;
    expect(index.builds, 1);
    int readsOf(void Function() change) {
      change();
      EntryReads.reset();
      index.records;
      final reads = EntryReads.count;
      sameAsWhole(entries, accounts, cats, index);
      return reads;
    }

    final bank = accounts.byId('bank')!;
    expect(readsOf(() => accounts.replace(bank.copyWith(name: '改名'))), 0);
    expect(readsOf(() => accounts.replace(bank.copyWith(archived: true))), 0);
    expect(readsOf(() => cats.add(Category('寵物', 'other', 0xFF5B8DB0))), 0);
    expect(
      readsOf(() => cats.replace('飲食', Category('飲食', 'food', 0xFF123456))),
      0,
    );
    // Its currency, as the shapes of a foreign entry rest on: its own
    // entries mapped again, and they alone.
    final usd = accounts.byId('usd')!;
    final own = entries.ofAccount('usd').length;
    expect(
      readsOf(
        () => accounts.replace(
          Account('usd', usd.name, AccountKind.bank, 0, currency: 'TWD'),
        ),
      ),
      inInclusiveRange(1, own * _mapReads),
    );
    // A name on the income side too: the entries naming it alone.
    final named = [
      for (final e in entries.all)
        if (e.category == '居家') e,
    ].length;
    expect(
      readsOf(() => cats.add(Category('居家', 'home', 0xFF000000, income: true))),
      inInclusiveRange(0, named * _mapReads),
    );
    expect(index.builds, 1);
  });

  test('prepare maps the book a slice a step, so the first ask maps none; '
      'a change meanwhile leaves it to the first ask', () async {
    final (entries, accounts, cats, index) = indexed(5000);
    var steps = 0;
    await index.prepare(() async {
      steps++;
      return true;
    });
    expect(steps, 3, reason: '${entries.length} entries, 2,000 a step');
    expect(index.builds, 1);
    EntryReads.reset();
    final records = index.records;
    expect(EntryReads.count, 0);
    sameAsWhole(entries, accounts, cats, index);
    expect(index.records, same(records));

    final (later, _, _, changed) = indexed(5000);
    await changed.prepare(() async {
      if (steps++ == 4) {
        later.add(entry('new', day(9, 1), EntryType.expense, 1, 'closed'));
      }
      return true;
    });
    expect(changed.builds, 0);
    final (_, _, _, stopped) = indexed(5000);
    await stopped.prepare(() async => false);
    expect(stopped.builds, 0);
    stopped.records;
    expect(stopped.builds, 1);
    // Asked already: nothing to prepare.
    await stopped.prepare(() async => fail('no step once asked'));
  });

  test('更多\'s count and 待檢查紀錄\'s list after the ledger\'s own '
      'changes are those of the same book opened afresh', () {
    final r = Random(7);
    var n = 0;
    final ledger = Ledger(
      today: day(10, 4),
      accounts: awkwardAccounts,
      categories: awkwardCategories(),
      entries: [...fitting, ...oldShapes],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      settings: BookSettingsRepository(
        autoFixes: [
          AutoFix(entry: 'usd-fee', kind: AutoFixKind.fee, on: day(10, 1)),
        ],
      ),
    );
    List<(String, String)> listed(ReviewList list) => [
      for (final i in [...list.toFix, ...list.autoFixed])
        (i.entry.id, i.problem),
    ];
    for (var step = 0; step < 60; step++) {
      final what = r.nextInt(10);
      final ids = [for (final e in ledger.entries.all) e.id];
      // What the rules refuse is left out, as the composer would.
      void refusedOrDone(void Function() change) {
        try {
          change();
        } on RecordRefused {
          return;
        }
      }

      if (what < 4) {
        refusedOrDone(() => ledger.entryCommands.add(anEntry(r, 'x${n++}')));
      } else if (what < 6) {
        ledger.entryCommands.remove(ids[r.nextInt(ids.length)]);
      } else if (what < 8) {
        final id = ids[r.nextInt(ids.length)];
        refusedOrDone(() => ledger.entryCommands.replace(anEntry(r, id)));
      } else if (ledger.accounts.byId('closed') == null) {
        ledger.accountCommands.addAccount(
          const Account('closed', '舊帳戶', AccountKind.bank, 0),
        );
      } else {
        ledger.accountCommands.updateAccount(
          ledger.accounts.byId('usd')!.copyWith(name: '美元 $step'),
        );
      }
      final kept = ReviewList.of(ledger);
      final afresh = ReviewList.of(
        Ledger(
          today: ledger.today,
          accounts: ledger.accounts.all,
          categories: ledger.categories.all,
          entries: ledger.entries.all,
          holdings: const [],
          budgets: const [],
          recurring: const [],
          settings: BookSettingsRepository(
            autoFixes: ledger.settings.autoFixes,
          ),
        ),
      );
      expect(kept.count, afresh.count, reason: 'step $step');
      expect(listed(kept), listed(afresh), reason: 'step $step');
    }
  });

  test('the fixes of the last days are shown whether or not they are kept '
      'in the order of their days', () {
    ReviewList listOf(List<AutoFix> fixes) => ReviewList.of(
      Ledger(
        today: day(10, 4),
        accounts: awkwardAccounts,
        categories: awkwardCategories(),
        entries: [...fitting, ...oldShapes],
        holdings: const [],
        budgets: const [],
        recurring: const [],
        settings: BookSettingsRepository(autoFixes: fixes),
      ),
    );
    List<String> shown(ReviewList list) => [
      for (final i in list.autoFixed) i.entry.id,
    ];
    final recent = AutoFix(
      entry: 'pay',
      kind: AutoFixKind.home,
      on: day(10, 1),
    );
    final old = AutoFix(entry: 'lend', kind: AutoFixKind.home, on: day(1, 1));
    final later = AutoFix(
      entry: 'shoes',
      kind: AutoFixKind.home,
      on: day(10, 2),
    );
    // As the book step adds them: the walk stops at the old one.
    expect(shown(listOf([old, recent, later])), ['shoes', 'pay']);
    // A clock put back between two runs: the fix before the old one is
    // still shown.
    expect(shown(listOf([recent, old, later])), ['shoes', 'pay']);
    expect(shown(listOf([later, old])), ['shoes']);
  });
}

/// The most reads of an entry's date and amount mapping it takes.
const _mapReads = 4;
