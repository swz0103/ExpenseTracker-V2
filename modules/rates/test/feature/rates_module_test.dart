import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_rates/feature.dart';
import 'package:ledger_rates/src/feature/rate_trend_page.dart';
import 'package:ledger_rates/src/feature/rates_button.dart';
import 'package:ledger_rates/src/feature/rates_page.dart';
import 'package:shell/points.dart';

import '../support/screen.dart';

void main() {
  testWidgets('it adds its two pages and its button on 更多, over the book '
      'each is given', (tester) async {
    final contributions = Contributions();
    final frame = FakeFrame();
    final given = <BookView>[];
    RatesModule.install(
      contributions,
      ModuleHost(),
      reads: (book) {
        given.add(book);
        return FakeBook();
      },
      changes: (_) => ChangeNotifier(),
      type: (_, {required code}) async => null,
    );
    final [rates, trend] = contributions.of(ShellPoints.pages).toList();
    expect((rates.key, rates.parent), (RatesPages.rates, null));
    expect((trend.key, trend.parent), (RatesPages.trend, RatesPages.rates));
    for (final (page, type) in [(rates, RatesPage), (trend, RateTrendPage)]) {
      await onScreen(
        tester,
        Builder(
          builder: (context) => page.build(
            context,
            PageContext(book: frame, edits: frame, nav: frame, id: 'JPY'),
          ),
        ),
      );
      expect(find.byType(type), findsOneWidget);
    }

    final button = contributions.of(ShellPoints.moreEntries).single;
    expect((button.group, button.order), (MoreGroup.plans, MoreOrder.rates));
    await onScreen(
      tester,
      Builder(
        builder: (context) =>
            button.build(context, MoreContext(book: frame, open: (_) {})),
      ),
    );
    expect(find.byType(RatesButton), findsOneWidget);
    expect(given, everyElement(frame));
  });
}
