import 'package:expense_tracker/src/app/module_pages.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shell/points.dart' show PageKey;
import 'package:ledger_rates/feature.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../../support/places.dart';
import '../../support/seeded_book.dart' show emptyBook;

/// 匯率 opened from an account in another currency: that currency, and
/// back to that account, from the currency's 走勢 too.
void main() {
  testWidgets('from an account kept in dollars, and back through the page '
      'to it', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, 400, 1, height: 1400, book: emptyBook());
    await go(tester, ['帳戶', '美元戶', '匯率']);
    // What is in it, into NT\$.
    final page = find.byTooltip(RateWords.swap);
    final dollars = find.bySemanticsLabel('美元 1,000');
    expect(page, findsOneWidget);
    expect(dollars, findsOneWidget);

    await go(tester, ['走勢']);
    final span = find.bySemanticsLabel(RateLineWords.span(RateSpan.year));
    expect(span, findsOneWidget);
    expect(page, findsNothing);
    await go(tester, ['~返回']);
    expect(dollars, findsOneWidget);
    await go(tester, ['~返回']);
    expect(page, findsNothing);
    expect(find.text('美元戶'), findsWidgets);
    expect(find.text(RateWords.title), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('an account kept in NT\$ has none to open', (tester) async {
    await show(tester, 400, 1, height: 1400, book: emptyBook());
    await go(tester, ['帳戶', '現金']);
    expect(find.text(RateWords.title), findsNothing);
  });

  test('a page under 匯率 leads back through it to where that was opened '
      'from', () {
    final pages = ModulePages.installed();
    const account = AccountRoute('usd');
    final opened = AppRoutes.ratesOf('USD', account: 'usd') as ModuleRoute;
    expect(pages.pageOf(opened.page), isNotNull);
    expect((opened.page, opened.id), (RatesPages.rates, 'USD'));
    expect(opened.parent, account);

    final trend = pages.route(RatesPages.trend, id: 'USD', from: account);
    expect(trend.parent, const ModuleRoute(RatesPages.rates, from: account));
    expect(trend.parent!.parent, account);
    // From 更多: no page before it but the tab.
    expect(pages.route(RatesPages.rates).parent, isNull);
    expect(
      const ModuleRoute(PageKey('a')),
      isNot(const ModuleRoute(PageKey('a'), from: account)),
    );
  });
}
