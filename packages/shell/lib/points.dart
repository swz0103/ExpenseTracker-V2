/// The contribution points the app's screens read and modules add to,
/// on the kernel's registry: `contributions.on(point).add(owner, item)`.
///
/// The ones in use: a module's pages ([ShellPoints.pages]), its entry on
/// 更多 ([ShellPoints.moreEntries]) and the accounts whose page is its
/// ([ShellPoints.accountPages]), with the balance sheet's rows
/// ([sheetClaims]) and [valuers], which the core reads and the kernel
/// therefore declares. The shape of settings and search items
/// ([ShellPoints.settings]) is fixed (P4-3c); 設定 reads it once the
/// import and export card moves. Proved by the prototypes, no user yet:
/// settings items, overview blocks, the composer's kinds and fields
/// (design D, Amenders). The rest are declared for the modules still to
/// move; each item's shape is provisional until its first user
/// (docs/architecture.md, 模組).
///
/// Every point keys its items, so a module installed twice, or two
/// owners naming one page, section or slot, is refused as it is added
/// (`DuplicateContribution`); a point read in an order says so with its
/// `orderOf` and is read with `Contributions.sorted`.
library;

import 'package:flutter/widgets.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model.dart' show AccountKind;

import 'book.dart';
import 'composer.dart';
import 'setting_topic.dart';

export 'book.dart';
export 'composer.dart';

/// A page of 設定, by key: the app's own pages and any a module adds.
extension type const SettingsPageKey(String value) implements Object {}

/// Settings a module adds to a page of 設定, by [key]: the cards [build]
/// draws from the book it is given, at [order] among the page's cards,
/// found by search through [topics]. Each card marks itself with its
/// topic's Findable (N8), as the app's own sections do, so one item may
/// carry a section of several cards under its own heads.
final class SettingsItem {
  const SettingsItem({
    required this.page,
    required this.key,
    required this.topics,
    required this.order,
    required this.build,
  });

  final SettingsPageKey page;
  final String key;
  final List<SettingTopic> topics;
  final int order;
  final Widget Function(BuildContext context, PageContext page) build;
}

/// A block of 總覽 a module adds: [key] keeps its place in the order the
/// person chose, [title] names it in the order's editor, and [order] is
/// where it stands before the person moves it.
final class OverviewBlockItem {
  const OverviewBlockItem({
    required this.key,
    required this.title,
    required this.order,
    required this.build,
  });

  final String key;
  final String title;
  final int order;
  final WidgetBuilder build;
}

/// A page a module adds, opened by its [key] (with an account's or other
/// record's id when it shows one) and returning to [parent], or to the
/// tab underneath when null. [build] draws it from what it is given.
final class ShellPage {
  const ShellPage({required this.key, required this.build, this.parent});

  final PageKey key;
  final PageKey? parent;
  final Widget Function(BuildContext context, PageContext page) build;
}

/// The groups of 更多, top to bottom: 報表與投資, 預算與往來, 分類與設定.
enum MoreGroup { reports, plans, setup }

/// A module's button on 更多, in [group] at [order] among the app's own
/// (theirs are 10, 20, 30… in the order they stand), drawn by [build]
/// with the module's own colour and glyph; `MoreContext.open` opens its
/// page.
final class MoreEntry {
  const MoreEntry({
    required this.key,
    required this.group,
    required this.order,
    required this.build,
  });

  final String key;
  final MoreGroup group;
  final int order;
  final Widget Function(BuildContext context, MoreContext more) build;
}

/// The accounts of [kind] whose page is a module's [page], wherever an
/// account is opened from (我的帳戶, a search, an entry); each kind's
/// page is one module's.
final class AccountPages {
  const AccountPages({required this.kind, required this.page});

  final AccountKind kind;
  final PageKey page;
}

/// A mark on a row of the entries' list for intents of [kind], such as
/// a loan payment's 還款 (declared; no user yet).
final class EntryMark {
  const EntryMark({required this.kind, required this.build});

  final IntentType kind;
  final Widget Function(BuildContext context, IntentId intent) build;
}

/// The page that edits an intent of [kind] kept outside the composer,
/// such as a stock split (declared; no user yet).
final class IntentEditor {
  const IntentEditor({required this.kind, required this.open});

  final IntentType kind;
  final Future<void> Function(BuildContext context, IntentId intent) open;
}

/// A column an import reads into a slot of a draft, by the [headers] a
/// file may give it (declared; no user yet). Made by [ImportColumn.of],
/// which binds the slot's type to what reads the cell, so a column read
/// back from the point never meets a value of another type.
final class ImportColumn {
  const ImportColumn._(this.headers, this.slot, this._apply);

  /// The column of [headers] read by [read] into [slot]; [read] gives
  /// null for a cell it cannot read.
  static ImportColumn of<T extends Object>({
    required List<String> headers,
    required Slot<T> slot,
    required T? Function(String cell) read,
  }) => ImportColumn._(headers, slot.id, (draft, cell) {
    final value = read(cell);
    if (value == null) return false;
    draft.set(slot, value);
    return true;
  });

  final List<String> headers;
  final SlotId slot;
  final bool Function(Draft draft, String cell) _apply;

  /// Reads [cell] into [draft]; false when it is not one, and the draft
  /// is left as it was.
  bool apply(Draft draft, String cell) => _apply(draft, cell);
}

/// What a composer suggests for a slot from the draft so far, such as a
/// rate, a fee or a tax (declared; no user yet). Made by
/// [FormDefault.of], which binds the slot's type to the suggestion.
final class FormDefault {
  const FormDefault._(this.slot, this._apply);

  /// [suggest]ed into [slot] while it is empty.
  static FormDefault of<T extends Object>({
    required Slot<T> slot,
    required T? Function(Draft draft) suggest,
  }) => FormDefault._(slot.id, (draft) {
    if (draft.get(slot) != null) return;
    draft.set(slot, suggest(draft));
  });

  final SlotId slot;
  final void Function(Draft draft) _apply;

  /// Fills the slot of [draft] when empty and a value is suggested.
  void apply(Draft draft) => _apply(draft);
}

/// The reminders a module asks for on a day (declared; no user yet).
final class ReminderSource {
  const ReminderSource({required this.key, required this.due});

  final String key;
  final List<({Day day, String said})> Function(Day today) due;
}

/// A check of the book a module adds to 檢查帳本 (declared; no user yet).
final class IntegrityCheck {
  const IntegrityCheck({required this.key, required this.problems});

  final String key;
  final List<String> Function(BookReader reader) problems;
}

/// A module's table kept in the backup, with its own [version]
/// (declared; no user yet).
final class BackupSection {
  const BackupSection({
    required this.key,
    required this.version,
    required this.write,
    required this.read,
  });

  final String key;
  final int version;
  final Object? Function() write;
  final void Function(Object? kept, int version) read;
}

/// A budget's scope a module offers: which accounts' spending counts
/// (declared; no user yet).
final class BudgetScope {
  const BudgetScope({
    required this.key,
    required this.label,
    required this.accounts,
  });

  final String key;
  final String label;
  final Set<AccountId> Function(AccountTree tree) accounts;
}

/// Every point of the shell, by name.
abstract final class ShellPoints {
  static const pages = ContributionPoint<ShellPage>(
    'shell.pages',
    keyOf: _pageKey,
  );
  static const moreEntries = ContributionPoint<MoreEntry>(
    'shell.moreEntries',
    keyOf: _moreKey,
    orderOf: _moreOrder,
  );
  static const accountPages = ContributionPoint<AccountPages>(
    'shell.accountPages',
    keyOf: _accountPagesKey,
  );
  static const settings = ContributionPoint<SettingsItem>(
    'shell.settings',
    keyOf: _settingKey,
    orderOf: _settingOrder,
  );
  static const overview = ContributionPoint<OverviewBlockItem>(
    'shell.overview',
    keyOf: _overviewKey,
    orderOf: _overviewOrder,
  );
  static const composerKinds = ContributionPoint<EntryKind>(
    'shell.composer.kinds',
    keyOf: _kindKey,
    orderOf: _kindOrder,
  );
  static const composerFields = ContributionPoint<ComposerField<Object>>(
    'shell.composer.fields',
    keyOf: _fieldKey,
    orderOf: _fieldOrder,
  );

  // Declared for the modules still to move; no contribution yet.
  static const entryMarks = ContributionPoint<EntryMark>(
    'shell.entryMarks',
    keyOf: _markKey,
  );
  static const editors = ContributionPoint<IntentEditor>(
    'shell.editors',
    keyOf: _editorKey,
  );
  static const importColumns = ContributionPoint<ImportColumn>(
    'shell.importColumns',
    keyOf: _columnKey,
  );
  static const formDefaults = ContributionPoint<FormDefault>(
    'shell.formDefaults',
    keyOf: _defaultKey,
  );
  static const reminders = ContributionPoint<ReminderSource>(
    'shell.reminders',
    keyOf: _reminderKey,
  );
  static const integrity = ContributionPoint<IntegrityCheck>(
    'shell.integrity',
    keyOf: _checkKey,
  );
  static const backupSections = ContributionPoint<BackupSection>(
    'shell.backupSections',
    keyOf: _sectionKey,
  );
  static const budgetScopes = ContributionPoint<BudgetScope>(
    'shell.budgetScopes',
    keyOf: _scopeKey,
  );

  /// Every point of the shell, for a test that no two share a name.
  static const all = <ContributionPoint<Object?>>[
    pages,
    moreEntries,
    accountPages,
    settings,
    overview,
    composerKinds,
    composerFields,
    entryMarks,
    editors,
    importColumns,
    formDefaults,
    reminders,
    integrity,
    backupSections,
    budgetScopes,
  ];

  static Object? _pageKey(ShellPage p) => p.key;
  static Object? _moreKey(MoreEntry e) => e.key;
  static int _moreOrder(MoreEntry e) => e.group.index * 1000 + e.order;
  static Object? _accountPagesKey(AccountPages a) => a.kind;
  static Object? _settingKey(SettingsItem s) => (s.page, s.key);
  static int _settingOrder(SettingsItem s) => s.order;
  static Object? _overviewKey(OverviewBlockItem o) => o.key;
  static int _overviewOrder(OverviewBlockItem o) => o.order;
  static Object? _kindKey(EntryKind k) => k.kind;
  static int _kindOrder(EntryKind k) => k.order;
  static Object? _fieldKey(ComposerField<Object> f) => f.slot.id;
  static int _fieldOrder(ComposerField<Object> f) => f.order;
  static Object? _markKey(EntryMark m) => m.kind;
  static Object? _editorKey(IntentEditor e) => e.kind;
  static Object? _columnKey(ImportColumn c) => c.slot;
  static Object? _defaultKey(FormDefault d) => d.slot;
  static Object? _reminderKey(ReminderSource r) => r.key;
  static Object? _checkKey(IntegrityCheck c) => c.key;
  static Object? _sectionKey(BackupSection b) => b.key;
  static Object? _scopeKey(BudgetScope b) => b.key;
}
