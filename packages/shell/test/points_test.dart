import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:shell/points.dart';
import 'package:design/setting_topic.dart';

const module = OwnerId('loans');

void main() {
  test('no two points share a name', () {
    final names = [for (final p in ShellPoints.all) p.name];
    expect(names.toSet(), hasLength(names.length));
    expect(names, hasLength(ShellPoints.all.length));
    expect(names, contains('shell.pages'));
  });

  test('a module adds to a point, the screen reads it with who added it', () {
    final c = Contributions();
    final item = SettingsItem(
      page: const SettingsPageKey('loans'),
      key: 'loans',
      topics: const [
        SettingTopic('貸款提醒', words: ['還款']),
      ],
      order: 10,
      build: (_, _) => const SizedBox(),
    );
    c.on(ShellPoints.settings).add(module, item);
    expect(c.owned(ShellPoints.settings), [(module, item)]);
    expect(
      c.of(ShellPoints.settings).single.topics.single.matches('還款'),
      isTrue,
    );
    expect(c.of(ShellPoints.moreEntries), isEmpty);
  });

  test('a point keys its items: one installed twice is refused', () {
    final c = Contributions();
    final page = ShellPage(
      key: const PageKey('loans.debts'),
      build: (_, _) => const SizedBox(),
    );
    c.on(ShellPoints.pages).add(module, page);
    expect(
      () => c.on(ShellPoints.pages).add(module, page),
      throwsA(isA<DuplicateContribution>()),
    );
    c
        .on(ShellPoints.accountPages)
        .add(
          module,
          const AccountPages(
            kind: AccountKind.loan,
            page: PageKey('loans.debts'),
          ),
        );
    expect(
      () => c
          .on(ShellPoints.accountPages)
          .add(
            const OwnerId('cards'),
            const AccountPages(kind: AccountKind.loan, page: PageKey('x')),
          ),
      throwsA(isA<DuplicateContribution>()),
    );
  });

  test('更多 reads its entries by group, then order, then owner', () {
    MoreEntry entry(String key, MoreGroup group, int order) => MoreEntry(
      key: key,
      group: group,
      order: order,
      build: (_, _) => const SizedBox(),
    );
    final c = Contributions();
    c.on(ShellPoints.moreEntries)
      ..add(const OwnerId('b'), entry('setup', MoreGroup.setup, 5))
      ..add(const OwnerId('b'), entry('b30', MoreGroup.plans, 30))
      ..add(const OwnerId('a'), entry('a30', MoreGroup.plans, 30))
      ..add(const OwnerId('a'), entry('first', MoreGroup.reports, 99));
    expect(
      [for (final e in c.sorted(ShellPoints.moreEntries)) e.key],
      ['first', 'a30', 'b30', 'setup'],
    );
  });

  test('every ordered point reads by its order, whoever added first', () {
    final c = Contributions();
    SettingsItem setting(String name, int order) => SettingsItem(
      page: const SettingsPageKey('p'),
      key: name,
      topics: [SettingTopic(name)],
      order: order,
      build: (_, _) => const SizedBox(),
    );
    c.on(ShellPoints.settings)
      ..add(module, setting('b', 2))
      ..add(module, setting('a', 1));
    expect([for (final s in c.sorted(ShellPoints.settings)) s.key], ['a', 'b']);
    expect(
      () => c.on(ShellPoints.settings).add(module, setting('a', 3)),
      throwsA(isA<DuplicateContribution>()),
    );
  });

  test('what a module page and a button on 更多 are given', () {
    const account = BookAccount(
      id: 'car',
      name: '車貸',
      kind: AccountKind.loan,
      currency: 'TWD',
      principal: 1000,
      rate: 215,
      months: 12,
      repay: 'even',
    );
    expect((account.rate, account.months, account.repay), (215, 12, 'even'));
    const key = PageKey('loans.debts');
    final opened = <PageKey>[];
    final more = MoreContext(book: _NoBook(), open: opened.add);
    more.open(key);
    expect(opened, [key]);
    final page = PageContext(
      book: more.book,
      edits: _NoBook(),
      nav: _NoBook(),
      id: 'car',
    );
    expect(page.id, 'car');
    // The budgets (P4-4), the recurring items (P4-5) and what was read
    // from outside the book are ones the pages follow.
    expect(BookTopic.values, hasLength(8));
    expect(BookTopic.values, contains(BookTopic.budgets));
    expect(BookTopic.values, contains(BookTopic.recurring));
    expect(BookTopic.values, contains(BookTopic.goals));
    expect(BookTopic.values, contains(BookTopic.captures));
  });
}

/// Stands for the app where nothing is asked of it.
final class _NoBook implements BookView, BookEdits, ShellNav {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
