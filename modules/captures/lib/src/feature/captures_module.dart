import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/capture_sources.dart';
import '../model/captures_book.dart';
import 'access_card.dart';
import 'captures_looks.dart';
import 'captures_page.dart';
import 'done_page.dart';

/// The captures module as the app's composition root takes it in: what it
/// adds to the contribution points, and nothing else.
abstract final class CapturesModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('captures');

  /// The page of 設定 its card stands on: 匯入與匯出.
  static const settingsPage = SettingsPageKey('importExport');

  /// Adds the module's contributions to [contributions]: 通知匣, those done with,
  /// and the cards of 設定 that turn the reading on, and the booking by itself.
  /// [reads] reads what waits in the book a page is given, in the frame it is
  /// in; [sources] is where that is heard of, and [looks] is what the app
  /// draws for it; [host] is what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required CapturesBook Function(BookView book, ShellNav nav) reads,
    required CaptureSources Function(BookView book) sources,
    required CapturesLooks looks,
  }) {
    CapturesScope scopeOf(PageContext page) => CapturesScope(
      page,
      reads(page.book, page.nav),
      looks,
      sources: sources(page.book),
    );
    contributions.on(ShellPoints.pages)
      ..add(
        owner,
        ShellPage(
          key: CapturesPages.captures,
          build: (context, page) => CapturesPage(scope: scopeOf(page)),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: CapturesPages.done,
          parent: CapturesPages.captures,
          build: (context, page) => CapturesDonePage(scope: scopeOf(page)),
        ),
      );
    contributions.on(ShellPoints.settings)
      ..add(
        owner,
        SettingsItem(
          page: settingsPage,
          key: 'captures',
          topics: AccessCard.topics,
          order: 10,
          build: (context, page) =>
              AccessCard(access: sources(page.book).notices),
        ),
      )
      ..add(
        owner,
        SettingsItem(
          page: settingsPage,
          key: 'captures.mail',
          topics: MailCard.topics,
          order: 11,
          build: (context, page) => MailCard(mail: sources(page.book).mail),
        ),
      )
      ..add(
        owner,
        SettingsItem(
          page: settingsPage,
          key: 'captures.booking',
          topics: SelfBookingCard.topics,
          order: 12,
          build: (context, page) =>
              SelfBookingCard(sources: sources(page.book)),
        ),
      );
  }
}
