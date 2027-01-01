import 'package:flutter/widgets.dart';
import 'package:kernel/kernel.dart' show Contributions;
import 'package:ledger_captures/ledger_captures.dart' show CaptureSources;
import 'package:shell/points.dart';

import 'module_registry.dart';
import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';
import '../features/backup/model/backup_manager.dart';
import '../features/lottery/model/lottery_feed.dart';
import '../features/lottery/model/lottery_numbers.dart';
import '../features/rates/model/rate_feed.dart';
import '../features/rates/model/rates_kept.dart';
import 'ledger_book.dart';
import 'platform_services.dart';

/// What the modules add to the screens: their pages, their buttons on 更多
/// and the pages of their accounts, from the modules installed once
/// ([ModuleRegistry]).
final class ModulePages {
  ModulePages(
    this.contributions, {
    this.lottery,
    this.rates,
    this.captures = const CaptureSources(),
    this.files,
  });

  /// The modules of [registry], or, with none (a preview, a test), as
  /// `installModules` installs them.
  factory ModulePages.installed({
    ModuleRegistry? registry,
    LotteryFeed? lottery,
    RateFeed? rates,
    CaptureSources captures = const CaptureSources(),
    BackupManager? files,
  }) => ModulePages(
    (registry ?? ModuleRegistry()).contributions,
    lottery: lottery,
    rates: rates,
    captures: captures,
    files: files,
  );

  /// The modules as the app runs them on [services]: what those download
  /// comes from there, or, with none (a preview, a test), is what is kept.
  factory ModulePages.served(PlatformServices services) =>
      ModulePages.installed(
        registry: services.modules,
        lottery:
            services.lottery ??
            LotteryFeed(services.preferences?.lottery ?? LotteryNumbers()),
        rates:
            services.rates ??
            RateFeed(services.preferences?.rates ?? RatesKept()),
        captures: services.captures,
        files: filesOf(services.backupManager),
      );

  final Contributions contributions;

  /// The invoice lottery's winning numbers, for 發票對獎; null where no
  /// page asks for them.
  final LotteryFeed? lottery;

  /// The rates 匯率 shows; null where no page asks for them.
  final RateFeed? rates;

  /// Where 通知匣 hears of purchases from.
  final CaptureSources captures;

  /// Where a module's page reads files from; none in the preview.
  final BackupManager? files;

  /// [ledger] as the modules read it.
  LedgerBook bookOf(Ledger ledger) => LedgerBook(
    ledger,
    files: files,
    lottery: lottery,
    rates: rates,
    captures: captures,
  );

  /// The module page [key], if a module adds it.
  ShellPage? pageOf(PageKey key) {
    for (final p in contributions.of(ShellPoints.pages)) {
      if (p.key == key) return p;
    }
    return null;
  }

  /// The module page that draws an account of [kind], if any.
  PageKey? accountPage(AccountKind kind) {
    for (final a in contributions.of(ShellPoints.accountPages)) {
      if (a.kind == kind) return a.page;
    }
    return null;
  }

  /// The route of the module page [key] on [id], back to where its
  /// module says, and from there to [from].
  ModuleRoute route(PageKey key, {String? id, AppRoute? from}) =>
      ModuleRoute(key, id: id, up: pageOf(key)?.parent, from: from);

  /// The module page [key] on [id] over [ledger], opening others through
  /// [nav]; null when no module adds it. A page under it leads back
  /// through it to where it was opened [from].
  Widget? build(
    Ledger ledger,
    Nav nav,
    PageKey key,
    String? id, {
    AppRoute? from,
  }) {
    final page = pageOf(key);
    if (page == null) return null;
    final book = bookOf(ledger);
    final frame = AppShellNav(
      nav,
      route: (to, {id}) =>
          route(to, id: id, from: pageOf(to)?.parent == key ? from : null),
    );
    return KeyedSubtree(
      key: ValueKey((key, id)),
      child: Builder(
        builder: (context) => page.build(
          context,
          PageContext(book: book, edits: book, nav: frame, id: id),
        ),
      ),
    );
  }
}
