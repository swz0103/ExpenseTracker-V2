import 'package:flutter/foundation.dart' show Listenable;
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/lottery_book.dart';
import 'lottery_button.dart';
import 'lottery_page.dart';
import 'lottery_scope.dart';

/// The lottery module as the app's composition root takes it in: what it
/// adds to the contribution points, and nothing else.
abstract final class LotteryModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('lottery');

  /// Adds the module's contributions to [contributions]: 發票對獎, and
  /// its button on 更多 with what the last draw brought or when the next
  /// one is. [reads] reads the invoices and the numbers of the book a
  /// page is given, and [changes] tells when those numbers change or a
  /// download starts or ends; [host] is what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required LotteryBook Function(BookView book) reads,
    required Listenable Function(BookView book) changes,
  }) {
    contributions
        .on(ShellPoints.pages)
        .add(
          owner,
          ShellPage(
            key: LotteryPages.lottery,
            build: (context, page) => LotteryPage(
              scope: LotteryScope(page, reads(page.book), changes(page.book)),
            ),
          ),
        );
    contributions
        .on(ShellPoints.moreEntries)
        .add(
          owner,
          MoreEntry(
            key: 'lottery',
            group: MoreGroup.plans,
            order: MoreOrder.lottery,
            build: (context, more) =>
                LotteryButton(more, reads(more.book), changes(more.book)),
          ),
        );
  }
}
