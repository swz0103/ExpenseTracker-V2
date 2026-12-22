import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_lottery/feature.dart';
import 'package:ledger_lottery/src/feature/lottery_button.dart';
import 'package:ledger_lottery/src/feature/lottery_page.dart';
import 'package:shell/points.dart';

import '../support/screen.dart';

void main() {
  testWidgets('it adds its page and its button on 更多, over the book each is '
      'given', (tester) async {
    final contributions = Contributions();
    final frame = FakeFrame();
    final given = <BookView>[];
    LotteryModule.install(
      contributions,
      ModuleHost(),
      reads: (book) {
        given.add(book);
        return FakeBook(autumnEntries);
      },
      changes: (_) => ChangeNotifier(),
    );
    final page = contributions.of(ShellPoints.pages).single;
    expect(page.key, LotteryPages.lottery);
    expect(page.parent, isNull);
    await onScreen(
      tester,
      Builder(
        builder: (context) => page.build(
          context,
          PageContext(book: frame, edits: frame, nav: frame),
        ),
      ),
    );
    expect(find.byType(LotteryPage), findsOneWidget);

    final button = contributions.of(ShellPoints.moreEntries).single;
    expect((button.group, button.order), (MoreGroup.plans, MoreOrder.lottery));
    await onScreen(
      tester,
      Builder(
        builder: (context) =>
            button.build(context, MoreContext(book: frame, open: (_) {})),
      ),
    );
    expect(find.byType(LotteryButton), findsOneWidget);
    expect(given, everyElement(frame));
  });
}
