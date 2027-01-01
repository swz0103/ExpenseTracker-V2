import 'package:design/design_system.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_investments/src/feature/holding_page.dart';
import 'package:ledger_investments/src/feature/investments.dart';
import 'package:ledger_investments/src/feature/investments_module.dart';
import 'package:ledger_investments/src/feature/past_page.dart';
import 'package:shell/points.dart';

import '../support/fake_investments.dart';

void main() {
  final book = FakeInvestments(
    holdings: const [
      Holding('2330', '台積電', shares: 1000, price: 600, cost: 500000, change: 0),
    ],
  );
  final navs = <Object?>[];
  final fees = <ShellNav>[];
  Contributions installed() {
    final contributions = Contributions();
    InvestmentsModule.install(
      contributions,
      const ModuleHost(),
      reads: (_, nav) {
        navs.add(nav);
        return book;
      },
      onFees: fees.add,
      looks: fakeLooks(),
    );
    return contributions;
  }

  test('the module adds 投資與股息, a holding returning to it, and its '
      'button on 更多 after 財務報表', () {
    final contributions = installed();
    final pages = contributions.of(ShellPoints.pages);
    expect(
      [for (final p in pages) (p.key, p.parent)],
      [
        (InvestmentsPages.investments, null),
        (InvestmentsPages.holding, InvestmentsPages.investments),
        (InvestmentsPages.past, InvestmentsPages.investments),
      ],
    );
    final more = contributions.of(ShellPoints.moreEntries).single;
    expect(
      (more.key, more.group, more.order),
      ('investments', MoreGroup.reports, MoreOrder.investments),
    );
    // After 財務報表 in its group.
    expect(MoreOrder.investments, greaterThan(MoreOrder.reports));
    expect(contributions.of(ShellPoints.accountPages), isEmpty);
    expect(InvestmentsModule.owner.value, 'investments');
  });

  testWidgets('投資 opens what the broker charges from its top', (tester) async {
    final frame = FakeFrame(book);
    final page = installed().of(ShellPoints.pages).first;
    await onScreen(
      tester,
      Builder(
        builder: (context) => page.build(
          context,
          PageContext(book: frame, edits: frame, nav: frame),
        ),
      ),
    );
    await tester.tap(find.byTooltip('券商手續費'));
    expect(fees, [frame]);
  });

  testWidgets('each page is built over the book and frame it is given', (
    tester,
  ) async {
    final frame = FakeFrame(book);
    final pages = installed().of(ShellPoints.pages).toList();
    for (final (page, id, type) in [
      (pages[0], null, InvestmentsPage),
      (pages[1], '2330', HoldingPage),
      (pages[2], null, PastInvestmentsPage),
    ]) {
      await onScreen(
        tester,
        Builder(
          builder: (context) => page.build(
            context,
            PageContext(book: frame, edits: frame, nav: frame, id: id),
          ),
        ),
      );
      expect(find.byType(type), findsOneWidget);
      expect(navs.last, frame);
      if (id != null) {
        expect(tester.widget<HoldingPage>(find.byType(type)).code, id);
      }
    }
  });

  testWidgets('the button on 更多 says the gain and opens 投資與股息', (tester) async {
    final opened = <PageKey>[];
    final frame = FakeFrame(book);
    final more = installed().of(ShellPoints.moreEntries).single;
    await onScreen(
      tester,
      Builder(
        builder: (context) =>
            more.build(context, MoreContext(book: frame, open: opened.add)),
      ),
    );
    expect(navs.last, isNull);
    expect(find.text('投資與股息'), findsOneWidget);
    expect(find.text('+100,000'), findsOneWidget);
    await tester.tap(find.byType(ToolButton));
    expect(opened, [InvestmentsPages.investments]);
  });

  testWidgets('with 隱藏金額 on, the button neither shows nor says '
      'the gain', (tester) async {
    final hidden = FakeInvestments(
      holdings: const [
        Holding(
          '2330',
          '台積電',
          shares: 1000,
          price: 600,
          cost: 500000,
          change: 0,
        ),
      ],
      hidden: true,
    );
    final contributions = Contributions();
    InvestmentsModule.install(
      contributions,
      const ModuleHost(),
      reads: (_, _) => hidden,
      onFees: (_) {},
      looks: fakeLooks(),
    );
    final frame = FakeFrame(hidden);
    final more = contributions.of(ShellPoints.moreEntries).single;
    await onScreen(
      tester,
      Builder(
        builder: (context) =>
            more.build(context, MoreContext(book: frame, open: (_) {})),
      ),
    );
    final button = tester.widget<ToolButton>(find.byType(ToolButton));
    expect(button.detail, isNot(contains('100,000')));
    expect(button.detail, pageBook(hidden).orDots('+100,000'));
    expect(button.spokenDetail, pageBook(hidden).spoken(100000));
    expect(button.spokenDetail, isNot(contains('100')));
  });
}
