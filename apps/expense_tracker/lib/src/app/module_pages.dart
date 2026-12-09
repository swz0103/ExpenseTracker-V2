import 'package:flutter/widgets.dart';
import 'package:kernel/kernel.dart' show Contributions;
import 'package:shell/points.dart';

import '../core/ledger/journal/module_registry.dart';
import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';
import 'ledger_book.dart';
import 'modules.dart';

/// What the modules add to the screens: their pages, their buttons on 更多
/// and the pages of their accounts, from the modules installed once
/// ([ModuleRegistry]) and shared with the journal's reader.
final class ModulePages {
  ModulePages(this.contributions);

  /// The modules of [registry], or, with none (a preview, a test), as
  /// `installModules` installs them.
  factory ModulePages.installed([ModuleRegistry? registry]) =>
      ModulePages((registry ?? ModuleRegistry(installModules)).contributions);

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
