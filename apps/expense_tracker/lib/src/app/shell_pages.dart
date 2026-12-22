import 'package:flutter/widgets.dart';

import '../core/ledger/ledger.dart';
import '../core/ledger/services/worth_trend.dart';
import '../core/navigation/nav.dart';
import '../features/accounts/model/account_settings.dart';
import '../features/accounts/ui/net_worth_page.dart';
import '../features/categories/ui/categories_page.dart';
import '../features/tags/ui/tags_page.dart';
import 'module_pages.dart';
import 'platform_services.dart';
import 'review_page.dart';
import 'settings_page.dart';

/// The page of 更多 at [page], which the frame opens over its tab.
Widget sectionPage(
  Ledger ledger,
  Nav nav,
  MoreDestination page, {
  required PlatformServices services,
  required ModulePages modules,
}) => switch (page) {
  MoreDestination.categories => CategoriesPage(ledger: ledger, nav: nav),
  MoreDestination.tags => TagsPage(ledger: ledger, nav: nav),
  MoreDestination.review => ReviewPage(ledger: ledger, nav: nav),
  MoreDestination.settings => SettingsPage(
    ledger: ledger,
    nav: nav,
    services: services,
    modules: modules,
  ),
};

/// The net worth over time read from [ledger].
WorthTrend worthTrendOf(Ledger ledger) => WorthTrend(
  balances: ledger.balanceService,
  today: ledger.today,
  entries: ledger.entries,
  accounts: ledger.accounts,
  market: ledger.marketData,
  remember: ledger.remember,
);

/// 淨資產, its milestones as far apart as [settings] keeps them.
Widget netWorthPage(Ledger ledger, Nav nav, AccountSettings? settings) =>
    ListenableBuilder(
      // Balances, and foreign accounts and holdings valued at the market.
      listenable: ledger.watch(const {
        Topic.entries,
        Topic.accounts,
        Topic.market,
      }),
      builder: (context, _) => NetWorthPage(
        trend: worthTrendOf(ledger),
        hidden: ledger.amounts.hidden,
        onBack: nav.back,
        settings: settings,
      ),
    );
