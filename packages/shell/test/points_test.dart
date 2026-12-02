import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:shell/points.dart';
import 'package:shell/setting_topic.dart';

const module = OwnerId('loans');
const transfer = IntentType('transfer');

/// A whole NT$ amount, kept as an int.
const paid = Slot<int>(SlotId('loans.paid'), encode: _same, decode: _whole);
Object? _same(int value) => value;
int? _whole(Object? kept) => kept is int ? kept : null;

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
    c
        .on(ShellPoints.overview)
        .add(
          module,
          OverviewBlockItem(
            key: 'loans',
            title: '貸款',
            order: 30,
            build: (_) => const Text(''),
          ),
        );
    expect(c.owned(ShellPoints.settings), [(module, item)]);
    expect(
      c.of(ShellPoints.settings).single.topics.single.matches('還款'),
      isTrue,
    );
    expect(c.of(ShellPoints.overview).single.key, 'loans');
    expect(c.of(ShellPoints.budgetScopes), isEmpty);
  });

  test('a draft keeps values by slot, and slots it does not know as they '
      'came', () {
    final draft = Draft.fromJson({'fx.home': 3200});
    expect(draft.get(paid), isNull);
    draft.set(paid, 5059);
    expect(draft.get(paid), 5059);
    expect(draft.toJson(), {'fx.home': 3200, 'loans.paid': 5059});
    draft.set(paid, null);
    expect(draft.toJson(), {'fx.home': 3200});
    // A value of another type under the slot reads as none.
    expect(Draft.fromJson({'loans.paid': 'x'}).get(paid), isNull);
  });

  test('an entry kind builds its intent from a draft and opens it again', () {
    final kind = EntryKind(
      kind: transfer,
      label: '轉帳',
      order: 3,
      build: (draft, id) => draft.get(paid) == null ? null : null,
      open: (intent) => Draft(),
    );
    final c = Contributions()..on(ShellPoints.composerKinds).add(module, kind);
    final read = c.of(ShellPoints.composerKinds).single;
    expect((read.kind, read.label, read.order), (transfer, '轉帳', 3));
    expect(read.build(Draft(), const IntentId('a')), isNull);
  });

  testWidgets('a field of a module draws from the draft and keeps a change, '
      'read back through the point however its type', (tester) async {
    final draft = Draft()..set(paid, 100);
    var changes = 0;
    final c = Contributions()
      ..on(ShellPoints.composerFields).add(
        module,
        ComposerField<int>(
          slot: paid,
          order: 10,
          kinds: {transfer},
          build: (context, host) => TextButton(
            onPressed: () => host.changed((host.value ?? 0) + 1),
            child: Text('${host.value} ${host.problem ?? ''}'),
          ),
        ),
      );
    final field = c.of(ShellPoints.composerFields).single;
    expect(field.order, 10);
    expect(field.kinds, {transfer});
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => field.buildIn(
            context,
            draft,
            changed: () => changes++,
            problem: '太多',
          ),
        ),
      ),
    );
    expect(find.text('100 太多'), findsOneWidget);
    await tester.tap(find.byType(TextButton));
    expect(draft.get(paid), 101);
    expect(changes, 1);
  });

  test(
    'the points declared for the modules still to move take their items',
    () {
      final c = Contributions();
      c
          .on(ShellPoints.entryMarks)
          .add(
            module,
            EntryMark(kind: transfer, build: (_, _) => const SizedBox()),
          );
      c
          .on(ShellPoints.editors)
          .add(module, IntentEditor(kind: transfer, open: (_, _) async {}));
      c
          .on(ShellPoints.importColumns)
          .add(
            module,
            ImportColumn.of(
              headers: const ['還款'],
              slot: paid,
              read: int.tryParse,
            ),
          );
      c
          .on(ShellPoints.formDefaults)
          .add(module, FormDefault.of(slot: paid, suggest: (_) => 5059));
      c
          .on(ShellPoints.reminders)
          .add(module, ReminderSource(key: 'loans.due', due: (_) => const []));
      c
          .on(ShellPoints.integrity)
          .add(
            module,
            IntegrityCheck(key: 'loans.paid', problems: (_) => const []),
          );
      c
          .on(ShellPoints.backupSections)
          .add(
            module,
            BackupSection(
              key: 'loans.terms',
              version: 1,
              write: () => const {},
              read: (_, _) {},
            ),
          );
      c
          .on(ShellPoints.budgetScopes)
          .add(
            module,
            BudgetScope(key: 'loans', label: '貸款', accounts: (_) => const {}),
          );
      expect(c.of(ShellPoints.entryMarks).single.kind, transfer);
      expect(c.of(ShellPoints.editors).single.kind, transfer);
      final read = Draft();
      expect(c.of(ShellPoints.importColumns).single.apply(read, '12'), isTrue);
      expect(read.get(paid), 12);
      final suggested = Draft();
      c.of(ShellPoints.formDefaults).single.apply(suggested);
      expect(suggested.get(paid), 5059);
      expect(
        c.of(ShellPoints.reminders).single.due(Day.stored(20261125)),
        isEmpty,
      );
      expect(c.of(ShellPoints.integrity).single.key, 'loans.paid');
      expect(c.of(ShellPoints.backupSections).single.version, 1);
      expect(
        c.of(ShellPoints.budgetScopes).single.accounts(AccountTree()),
        isEmpty,
      );
    },
  );

  testWidgets('read back from their points, the typed items of a module '
      'keep their own type (review 46, 6)', (tester) async {
    final c = Contributions();
    c
        .on(ShellPoints.importColumns)
        .add(
          module,
          ImportColumn.of<int>(
            headers: const ['還款'],
            slot: paid,
            read: int.tryParse,
          ),
        );
    c
        .on(ShellPoints.formDefaults)
        .add(module, FormDefault.of<int>(slot: paid, suggest: (_) => 7));
    c
        .on(ShellPoints.composerFields)
        .add(
          module,
          ComposerField<int>(
            slot: paid,
            order: 1,
            build: (context, host) => Text('${host.value}'),
          ),
        );
    // As the importer and the composer read them: without the slot's
    // type, which used to fail with a TypeError.
    final column = c.of(ShellPoints.importColumns).single;
    final draft = Draft();
    expect(column.apply(draft, 'abc'), isFalse);
    expect(draft.toJson(), isEmpty);
    expect(column.apply(draft, '12'), isTrue);
    expect(column.slot, paid.id);
    final empty = Draft();
    c.of(ShellPoints.formDefaults).single.apply(empty);
    expect(empty.get(paid), 7);
    // What the person typed is kept, not suggested over.
    c.of(ShellPoints.formDefaults).single.apply(draft);
    expect(draft.get(paid), 12);
    final ComposerField<Object> field = c.of(ShellPoints.composerFields).single;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => field.buildIn(context, draft, changed: () {}),
        ),
      ),
    );
    expect(find.text('12'), findsOneWidget);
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
    final field = ComposerField<int>(
      slot: paid,
      order: 1,
      build: (_, _) => const SizedBox(),
    );
    c.on(ShellPoints.composerFields).add(module, field);
    expect(
      () => c.on(ShellPoints.composerFields).add(const OwnerId('other'), field),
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
    OverviewBlockItem block(String key, int order) => OverviewBlockItem(
      key: key,
      title: key,
      order: order,
      build: (_) => const SizedBox(),
    );
    c.on(ShellPoints.overview)
      ..add(module, block('y', 20))
      ..add(module, block('x', 10));
    EntryKind kind(String name, int order) => EntryKind(
      kind: IntentType(name),
      label: name,
      order: order,
      build: (_, _) => null,
      open: (_) => null,
    );
    c.on(ShellPoints.composerKinds)
      ..add(module, kind('sell', 2))
      ..add(module, kind('buy', 1));
    c.on(ShellPoints.composerFields)
      ..add(
        module,
        ComposerField<int>(
          slot: paid,
          order: 2,
          build: (_, _) => const SizedBox(),
        ),
      )
      ..add(
        module,
        ComposerField<int>(
          slot: const Slot<int>(SlotId('other'), encode: _same, decode: _whole),
          order: 1,
          build: (_, _) => const SizedBox(),
        ),
      );
    c
        .on(ShellPoints.entryMarks)
        .add(
          module,
          EntryMark(kind: transfer, build: (_, _) => const SizedBox()),
        );
    expect([for (final s in c.sorted(ShellPoints.settings)) s.key], ['a', 'b']);
    expect([for (final o in c.sorted(ShellPoints.overview)) o.key], ['x', 'y']);
    expect(
      [for (final k in c.sorted(ShellPoints.composerKinds)) k.label],
      ['buy', 'sell'],
    );
    expect(
      [for (final f in c.sorted(ShellPoints.composerFields)) f.slot.id],
      ['other', 'loans.paid'],
    );
    expect(
      () => c
          .on(ShellPoints.entryMarks)
          .add(
            module,
            EntryMark(kind: transfer, build: (_, _) => const SizedBox()),
          ),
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
    // The budgets (P4-4) and the recurring items (P4-5) are ones the
    // pages follow.
    expect(BookTopic.values, hasLength(6));
    expect(BookTopic.values, contains(BookTopic.budgets));
    expect(BookTopic.values, contains(BookTopic.recurring));
  });
}

/// Stands for the app where nothing is asked of it.
final class _NoBook implements BookView, BookEdits, ShellNav {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
