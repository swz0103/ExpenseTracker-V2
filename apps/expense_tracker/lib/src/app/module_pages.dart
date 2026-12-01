import 'package:flutter/widgets.dart';
import 'package:kernel/kernel.dart' show Contributions, ModuleHost;
import 'package:shell/points.dart';

import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';
import 'ledger_book.dart';
import 'modules.dart';

/// What the modules add to the screens, installed once for the app
/// frame (nothing to value: the journal's reader has its own): their
/// pages, their buttons on 更多 and the pages of their accounts.
final class ModulePages {
  ModulePages(this.contributions);

  /// The modules as `installModules` installs them.
  factory ModulePages.installed() {
    final contributions = Contributions();
    installModules(contributions, const ModuleHost());
    return ModulePages(contributions);
  }

  final Contributions contributions;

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
    final book = LedgerBook(ledger);
    final frame = AppShellNav(nav, route: route);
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
