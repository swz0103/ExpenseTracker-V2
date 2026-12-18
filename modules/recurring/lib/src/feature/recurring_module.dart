import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart' show ToolColors;
import 'package:design/words/words.dart';
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/recurring_reads.dart';
import '../model/words.dart';
import 'recurring_lists.dart';
import 'recurring_looks.dart';
import 'recurring_page.dart';

/// The recurring module as the app's composition root takes it in: what
/// it adds to the contribution points, and nothing else. The app reaches
/// the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
///
/// Booking an item writes entries through the ledger, so it stays the
/// app's: the automatic booking as the ledger opens, the form that adds
/// or changes an item ([RecurringLooks.edit]) and the composer the
/// calendar's 入帳 opens on [RecurringBook.booking].
abstract final class RecurringModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('recurring');

  /// Adds the module's contributions to [contributions]: 定期交易 and
  /// the pages under it, and its button on 更多. [reads] reads the
  /// recurring items of the book a page is given, and [looks] is what the
  /// app draws and does for them; [host] is what the app gives every
  /// module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required RecurringBook Function(BookView book) reads,
    required RecurringLooks looks,
  }) {
    RecurringScope scope(PageContext page) =>
        RecurringScope(page, reads(page.book), looks);
    contributions.on(ShellPoints.pages)
      ..add(
        owner,
        ShellPage(
          key: RecurringPages.main,
          build: (context, page) => RecurringPage(scope: scope(page)),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: RecurringPages.manage,
          parent: RecurringPages.main,
          build: (context, page) => RecurringManage(scope: scope(page)),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: RecurringPages.subscriptions,
          parent: RecurringPages.main,
          build: (context, page) => RecurringSubscriptions(scope: scope(page)),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: RecurringPages.paused,
          parent: RecurringPages.main,
          build: (context, page) => RecurringPaused(scope: scope(page)),
        ),
      );
    contributions
        .on(ShellPoints.moreEntries)
        .add(
          owner,
          MoreEntry(
            key: 'recurring',
            group: MoreGroup.plans,
            order: MoreOrder.recurring,
            build: (context, more) => ToolButton(
              glyph: Glyph.cycleCalendar,
              color: ToolColors.recurring,
              label: RecurringWords.title,
              // What is due shows here, not as a tile of its own.
              detail: moreDetail(reads(more.book), today: more.book.today),
              onTap: () => more.open(RecurringPages.main),
            ),
          ),
        );
  }

  /// 定期交易's line on 更多: how many are due, else the next day one
  /// falls due (with its year when not this year, R95-3), else that none
  /// is: an item with no day left to fall due on (ended) says none, never
  /// 下一筆 with no day.
  static String moreDetail(RecurringBook book, {required DateTime today}) {
    final due = book.due;
    if (due.isNotEmpty) return RecurringWords.dueOnMore(due.length);
    for (final r in book.upcoming) {
      if (book.nextDate(r) case final d?) {
        return RecurringWords.nextOnMore(formatDay(d, today: today));
      }
    }
    return Words.noDue;
  }
}
