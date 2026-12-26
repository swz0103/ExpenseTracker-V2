import 'package:flutter/foundation.dart' show Listenable;
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/rates_book.dart';
import 'rate_trend_page.dart';
import 'rates_button.dart';
import 'rates_page.dart';
import 'rates_scope.dart';

/// The rates module as the app's composition root takes it in: what it
/// adds to the contribution points, and nothing else.
abstract final class RatesModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('rates');

  /// Adds the module's contributions to [contributions]: 匯率, a
  /// currency's 走勢 under it, and the button on 更多. [reads] reads the
  /// rates for the book a page is given, [changes] tells when they or what
  /// is kept of the page change, and [type] is the app's calculator;
  /// [host] is what the app gives every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required RatesBook Function(BookView book) reads,
    required Listenable Function(BookView book) changes,
    required TypeSum type,
  }) {
    RatesScope scope(PageContext page) =>
        RatesScope(page, reads(page.book), changes(page.book), type);
    contributions.on(ShellPoints.pages)
      ..add(
        owner,
        ShellPage(
          key: RatesPages.rates,
          build: (context, page) => RatesPage(scope: scope(page)),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: RatesPages.trend,
          parent: RatesPages.rates,
          build: (context, page) => RateTrendPage(scope: scope(page)),
        ),
      );
    contributions
        .on(ShellPoints.moreEntries)
        .add(
          owner,
          MoreEntry(
            key: 'rates',
            group: MoreGroup.plans,
            order: MoreOrder.rates,
            build: (context, more) =>
                RatesButton(more, reads(more.book), changes(more.book)),
          ),
        );
  }
}
