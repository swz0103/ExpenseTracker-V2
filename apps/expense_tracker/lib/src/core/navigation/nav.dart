import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter/widgets.dart';

import 'package:shell/book.dart' show PageKey;
import 'package:design/setting_topic.dart';
import 'package:design/words/words.dart';

import '../platform/sync_job.dart';
import '../ledger/ledger.dart';
import 'back_first.dart';

/// The pages under 更多, each opened over the tab with a back arrow.
enum MoreDestination { categories, settings, tags, review }

/// The pages under 設定, each with a back arrow to it.
enum SettingsDestination {
  backup('備份與還原'),
  importExport('匯入與匯出'),
  reminders('通知與提醒'),
  security('安全'),
  appearance('外觀與操作'),

  /// Opened from 投資, not from a card of 設定.
  brokerFee(Words.brokerFee),
  about('關於'),
  trash('最近刪除');

  const SettingsDestination(this.label);

  final String label;
}

/// A page the app frame can open: a [MoreDestination], an account or a
/// module's page. Typed, so a page is told what it shows rather than
/// parsing a key, and the frame can check the account is still there.
sealed class AppRoute {
  const AppRoute();

  /// Where back leads from here; null for the tab underneath.
  AppRoute? get parent => null;
}

final class SectionRoute extends AppRoute {
  const SectionRoute(this.section);

  final MoreDestination section;

  @override
  bool operator ==(Object other) =>
      other is SectionRoute && other.section == section;

  @override
  int get hashCode => section.hashCode;
}

/// An account's page; a card's shows its statement.
final class AccountRoute extends AppRoute {
  const AccountRoute(this.id);

  final String id;

  @override
  bool operator ==(Object other) => other is AccountRoute && other.id == id;

  @override
  int get hashCode => Object.hash(AccountRoute, id);
}

/// 淨資產: how the net worth moved, from its card on 帳戶.
final class NetWorthRoute extends AppRoute {
  const NetWorthRoute();
}

/// A page a module adds (`ShellPoints.pages`), on the record [id] when
/// it shows one, returning to the module's page [up] and from there to
/// [from], the page it was opened from, or to the tab underneath when
/// none.
final class ModuleRoute extends AppRoute {
  const ModuleRoute(this.page, {this.id, this.up, this.from});

  final PageKey page;
  final String? id;
  final PageKey? up;

  /// Given for a page opened from another than its own [up], such as 匯率
  /// from an account.
  final AppRoute? from;

  @override
  AppRoute? get parent => switch (up) {
    final up? => ModuleRoute(up, from: from),
    null => from,
  };

  @override
  bool operator ==(Object other) =>
      other is ModuleRoute &&
      other.page == page &&
      other.id == id &&
      other.from == from;

  @override
  int get hashCode => Object.hash(ModuleRoute, page, id, from);
}

/// 標籤與商家: where a merchant's page goes back to.
final class MerchantsRoute extends AppRoute {
  const MerchantsRoute();
}

/// A tag's page, or a merchant's, which returns to 標籤與商家 on the
/// half it came from.
final class TagRoute extends AppRoute {
  const TagRoute(this.name, {this.merchant = false});

  final String name;
  final bool merchant;

  @override
  AppRoute get parent => merchant ? const MerchantsRoute() : AppRoutes.tags;

  @override
  bool operator ==(Object other) =>
      other is TagRoute && other.name == name && other.merchant == merchant;

  @override
  int get hashCode => Object.hash(TagRoute, name, merchant);
}

/// A page of 設定, which returns to it (券商手續費 to 投資, where its button
/// is); opened from a search, with the setting [sought], which the page
/// shows and marks.
final class SettingsRoute extends AppRoute {
  const SettingsRoute(this.part, {this.sought});

  final SettingsDestination part;
  final SettingTopic? sought;

  @override
  AppRoute get parent => part == SettingsDestination.brokerFee && sought == null
      ? AppRoutes.investments
      : AppRoutes.settings;

  @override
  bool operator ==(Object other) =>
      other is SettingsRoute && other.part == part && other.sought == sought;

  @override
  int get hashCode => Object.hash(SettingsRoute, part, sought);
}

/// What 搜尋 looks among, as the pills over what it found choose: all of
/// it, or one kind.
enum SearchKind { all, records, merchants, recurring, settings }

/// 搜尋, from the magnifier on 首頁: on [words] already looked for, among
/// [kind], when come back to from something it found.
final class SearchRoute extends AppRoute {
  const SearchRoute({this.words = '', this.kind = SearchKind.all});

  final String words;
  final SearchKind kind;

  @override
  bool operator ==(Object other) =>
      other is SearchRoute && other.words == words && other.kind == kind;

  @override
  int get hashCode => Object.hash(SearchRoute, words, kind);
}

/// 紀錄 on what a [search] finds, as 看全部 on 搜尋 opens it: the tab
/// itself opens on the month.
final class RecordsRoute extends AppRoute {
  const RecordsRoute({required this.search});

  final String search;

  @override
  bool operator ==(Object other) =>
      other is RecordsRoute && other.search == search;

  @override
  int get hashCode => Object.hash(RecordsRoute, search);
}

/// The [page] of something a search found, which returns to that search
/// rather than to where the page is usually opened from.
final class FoundRoute extends AppRoute {
  const FoundRoute(this.page, {required this.from});

  final AppRoute page;
  final SearchRoute from;

  @override
  AppRoute get parent => from;

  @override
  bool operator ==(Object other) =>
      other is FoundRoute && other.page == page && other.from == from;

  @override
  int get hashCode => Object.hash(FoundRoute, page, from);
}

/// The places pages open, by name.
abstract final class AppRoutes {
  // Each module page by its key alone, so core needs no module:
  // modules_test checks that every one is a page installed.

  /// 投資與股息, the investments module's page
  /// (`InvestmentsPages.investments`).
  static const investments = ModuleRoute(PageKey('investments.investments'));

  /// 預算管理, the budgets module's page (`BudgetsPages.budgets`).
  static const budgets = ModuleRoute(PageKey('budgets.budgets'));

  /// 定期交易, the recurring module's page (`RecurringPages.main`).
  static const recurring = ModuleRoute(PageKey('recurring.recurring'));

  /// 月結回顧 of a month, the recap module's page (`RecapPages.recap`).
  static AppRoute recap(YearMonth month) =>
      ModuleRoute(const PageKey('recap.recap'), id: '$month');

  /// 匯率 of [currency] into NT$, the rates module's page
  /// (`RatesPages.rates`), opened from [account] and back to it.
  static AppRoute ratesOf(String currency, {required String account}) =>
      ModuleRoute(
        const PageKey('rates.rates'),
        id: currency,
        from: AccountRoute(account),
      );

  /// 通知匣, the captures module's page (`CapturesPages.captures`).
  static const captures = ModuleRoute(PageKey('captures.captures'));
  static const categories = SectionRoute(MoreDestination.categories);
  static const settings = SectionRoute(MoreDestination.settings);
  static const tags = SectionRoute(MoreDestination.tags);

  /// 待檢查紀錄, from 更多 while it lists any.
  static const review = SectionRoute(MoreDestination.review);

  /// 搜尋 over the whole book and the settings, from 首頁.
  static const search = SearchRoute();

  /// 淨資產's own page, under 帳戶.
  static const netWorth = NetWorthRoute();

  static AppRoute account(String id) => AccountRoute(id);

  static AppRoute tag(String name) => TagRoute(name);
  static AppRoute merchant(String name) => TagRoute(name, merchant: true);
  static AppRoute settingsPart(
    SettingsDestination part, {
    SettingTopic? sought,
  }) => SettingsRoute(part, sought: sought);
}

/// What an entry opened straight to be changed starts on, from the quick
/// menu a long press on it opens: its day, or whom it was paid for.
enum ComposeStart { date, lend }

/// What a page may ask of the app frame.
final class Nav {
  const Nav({
    required this.open,
    required this.back,
    required this.compose,
    required this.showEntry,
    this.composeOn,
    this.changeEntry,
    this.market,
    this.saveFile,
    this.backSteps,
  });

  /// Opens a page from [AppRoutes].
  final ValueChanged<AppRoute> open;

  /// Returns from an opened page.
  final VoidCallback back;

  /// Opens the composer for a new entry of `type`, filled in from
  /// `draft` if given, or to show and edit `entry`.
  final Future<void> Function({EntryType type, Entry? entry, Entry? draft})
  compose;

  /// Opens the composer for a new entry on a day chosen on the page, which
  /// [compose] would date today; none where the page chooses no day.
  final ValueChanged<DateTime>? composeOn;

  /// Shows an entry's details, with delete and edit.
  final ValueChanged<Entry> showEntry;

  /// Opens an entry straight to be changed, on what the start asks for;
  /// none where entries are only looked at.
  final void Function(Entry entry, ComposeStart start)? changeEntry;

  /// Closing prices and rates, to refresh and to say how they stand; none
  /// in the preview.
  final SyncJob? market;

  /// Each stock's past daily closes, when [market] keeps them.
  PriceHistory? get prices => switch (market) {
    final PriceHistory history => history,
    _ => null,
  };

  /// Hands a file made on the page, such as a report as a picture, to the
  /// person to keep outside the app; false when they cancel. None in the
  /// preview.
  final Future<bool> Function(String name, List<int> bytes)? saveFile;

  /// What the page does with the system back before the frame leaves it
  /// ([BackFirst]).
  final BackSteps? backSteps;
}
