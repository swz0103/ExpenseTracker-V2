import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:shell/points.dart';
import 'package:shell/setting_topic.dart';

/// Every public class and extension type of the shell built by a call
/// that is not const, so its constructor's lines run in this test
/// whatever the others build as constants: a const call runs no line,
/// and which test's coverage landed decided whether one counted.
void main() {
  test('every type of the shell builds from values given at run time', () {
    final name = DateTime.now().year > 0 ? 'x' : 'y';
    Widget none(BuildContext _, Object? _) => const SizedBox();
    final key = PageKey(name);
    final account = BookAccount(
      id: name,
      name: name,
      kind: AccountKind.cash,
      currency: name,
    );
    final topic = SettingTopic(name, words: [name]);
    final slot = Slot<int>(
      SlotId(name),
      encode: (v) => v,
      decode: (v) => v is int ? v : null,
    );
    final book = _Fake();
    final built = <Object>[
      key,
      SettingsPageKey(name),
      account,
      topic,
      slot,
      PageContext(book: book, edits: book, nav: book, id: name),
      MoreContext(book: book, open: (_) {}),
      SettingsItem(
        page: SettingsPageKey(name),
        key: name,
        topics: [topic],
        order: 1,
        build: none,
      ),
      OverviewBlockItem(
        key: name,
        title: name,
        order: 1,
        build: (c) => none(c, null),
      ),
      ShellPage(key: key, build: none),
      MoreEntry(key: name, group: MoreGroup.plans, order: 1, build: none),
      AccountPages(kind: AccountKind.loan, page: key),
      EntryMark(kind: IntentType(name), build: none),
      IntentEditor(kind: IntentType(name), open: (_, _) async {}),
      ReminderSource(key: name, due: (_) => const []),
      IntegrityCheck(key: name, problems: (_) => const []),
      BackupSection(key: name, version: 1, write: () => null, read: (_, _) {}),
      BudgetScope(key: name, label: name, accounts: (_) => const {}),
      EntryKind(
        kind: IntentType(name),
        label: name,
        order: 1,
        build: (_, _) => null,
        open: (_) => null,
      ),
      FieldHost<int>(value: 1, changed: (_) {}),
      ComposerField<int>(slot: slot, order: 1, build: none),
    ];
    expect(built, hasLength(21));
    expect(account.paid, isEmpty);
    expect(topic.matches(name), isTrue);
  });
}

/// A book, its edits and a frame that are never asked anything.
final class _Fake implements BookView, BookEdits, ShellNav {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
