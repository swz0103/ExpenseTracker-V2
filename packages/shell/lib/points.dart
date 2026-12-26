/// The contribution points the app's screens read and modules add to,
/// on the kernel's registry: `contributions.on(point).add(owner, item)`.
///
/// A module's pages ([ShellPoints.pages]), its entry on 更多
/// ([ShellPoints.moreEntries]), the accounts whose page is its
/// ([ShellPoints.accountPages]) and its cards on 設定 with the topics
/// search finds ([ShellPoints.settings]). Only points with a user are declared: the shapes
/// once declared ahead of one (overview blocks, the composer's kinds and
/// fields, entry marks, editors, import columns, form defaults,
/// reminders, integrity checks, backup sections, budget scopes) are
/// recorded in docs/architecture/modules.md as the design to restore when
/// a first user appears (review 101, R101-4).
///
/// Every point keys its items, so a module installed twice, or two
/// owners naming one page, section or slot, is refused as it is added
/// (`DuplicateContribution`); a point read in an order says so with its
/// `orderOf` and is read with `Contributions.sorted`.
library;

import 'package:design/setting_topic.dart';
import 'package:flutter/widgets.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model.dart' show AccountKind;

import 'book.dart';

export 'book.dart';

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

/// Where each button of 更多 stands in its [MoreGroup], the modules' and
/// the app's own alike: the one table of the page's order, so a button is
/// moved here and nowhere else (review 101, R101-8). Read by group, then
/// by these numbers; a new button takes a free number in its group.
abstract final class MoreOrder {
  // 報表與投資 ([MoreGroup.reports]).

  /// 財務報表 (reports module).
  static const reports = 10;

  /// 投資與股息 (investments module).
  static const investments = 20;

  /// 存錢目標 (goals module).
  static const goals = 30;

  // 預算與往來 ([MoreGroup.plans]).

  /// 預算管理 (budgets module).
  static const budgets = 10;

  /// 定期交易 (recurring module).
  static const recurring = 20;

  /// 代墊與借貸 (loans module).
  static const loans = 30;

  /// 發票對獎 (lottery module).
  static const lottery = 40;

  /// 匯率 (rates module).
  static const rates = 50;

  // 分類與設定 ([MoreGroup.setup]): the app's own.

  /// 分類.
  static const categories = 10;

  /// 標籤與商家.
  static const tags = 20;

  /// 設定.
  static const settings = 30;
}

/// A module's button on 更多, in [group] at [order] ([MoreOrder]) among
/// the app's own, drawn by [build] with the module's own colour
/// (`ToolColors`) and glyph; `MoreContext.open` opens its page.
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
/// account is opened from (帳戶, a search, an entry); each kind's
/// page is one module's.
final class AccountPages {
  const AccountPages({required this.kind, required this.page});

  final AccountKind kind;
  final PageKey page;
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

  /// Every point of the shell, for a test that no two share a name.
  static const all = <ContributionPoint<Object?>>[
    pages,
    moreEntries,
    accountPages,
    settings,
  ];

  static Object? _pageKey(ShellPage p) => p.key;
  static Object? _moreKey(MoreEntry e) => e.key;
  static int _moreOrder(MoreEntry e) => e.group.index * 1000 + e.order;
  static Object? _accountPagesKey(AccountPages a) => a.kind;
  static Object? _settingKey(SettingsItem s) => (s.page, s.key);
  static int _settingOrder(SettingsItem s) => s.order;
}
