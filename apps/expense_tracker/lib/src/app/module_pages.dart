import 'package:flutter/widgets.dart';
import 'package:kernel/kernel.dart' show Contributions;
import 'package:ledger_captures/ledger_captures.dart'
    show NoNotices, NoticeAccess;
import 'package:shell/points.dart';

import 'module_registry.dart';
import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';
import '../features/investments/model/holding_names.dart';
import '../features/lottery/model/lottery_feed.dart';
import 'ledger_book.dart';

/// What the modules add to the screens: their pages, their buttons on 更多
/// and the pages of their accounts, from the modules installed once
/// ([ModuleRegistry]).
final class ModulePages {
  ModulePages(
    this.contributions, {
    this.holdingNames,
    this.lottery,
    this.notices = const NoNotices(),
  });

  /// The modules of [registry], or, with none (a preview, a test), as
  /// `installModules` installs them.
  factory ModulePages.installed([
    ModuleRegistry? registry,
    HoldingNames? holdingNames,
    LotteryFeed? lottery,
    NoticeAccess notices = const NoNotices(),
  ]) => ModulePages(
    (registry ?? ModuleRegistry()).contributions,
    holdingNames: holdingNames,
    lottery: lottery,
    notices: notices,
  );

  final Contributions contributions;

  /// The short names given to stocks, for 投資; null where none are kept.
  final HoldingNames? holdingNames;

  /// The invoice lottery's winning numbers, for 發票對獎; null where no
  /// page asks for them.
  final LotteryFeed? lottery;

  /// Whether the phone lets its notices be read, for 通知匣.
  final NoticeAccess notices;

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
  /// module says.
  ModuleRoute route(PageKey key, {String? id}) =>
      ModuleRoute(key, id: id, up: pageOf(key)?.parent);

  /// The module page [key] on [id] over [ledger], opening others through
  /// [nav]; null when no module adds it.
  Widget? build(Ledger ledger, Nav nav, PageKey key, String? id) {
    final page = pageOf(key);
    if (page == null) return null;
    final book = LedgerBook(ledger, lottery: lottery, notices: notices);
    final frame = AppShellNav(nav, route: route, holdingNames: holdingNames);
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
