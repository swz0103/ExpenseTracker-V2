import 'package:design/keys.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart';
import '../../support/seeded_book.dart' show emptyBook;

/// 代墊與借貸's loan card: its bar is read as 已還 and a percent, and the
/// card as its name, what is owed, what was borrowed and that share
/// (review 16: progress semantics, the loan's bar). And its people: 收回
/// on a row, 幫某人付錢 under them and 已結清 for the rest.
void main() {
  testWidgets('a loan\'s bar is read as 已還 N%, as the card says it', (
    tester,
  ) async {
    final ledger = emptyBook()
      ..accountCommands.addAccount(
        const Account(
          'loan',
          '車貸',
          AccountKind.loan,
          -300000,
          principal: 400000,
        ),
      );
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['更多', '代墊與借貸']);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    // 400,000 borrowed, 300,000 owed: 100,000 / 400,000 = 25% paid.
    expect((bar.semanticsLabel, bar.semanticsValue), ('已還', '25%'));
    expect(
      find.bySemanticsLabel('車貸，尚欠 300,000 元，原借 400,000 元，已還 25%'),
      findsOneWidget,
    );
  });

  testWidgets('review 58, 1: the demo friend owing 3,200 from the start '
      'is not 沒有欠款, and what they owe adds up', (tester) async {
    final ledger = demoLedger();
    final owed = ledger.reportService.owedBy('lent');
    expect(
      owed.fold(0, (sum, o) => sum + o.$2),
      ledger.balanceService.balance('lent'),
    );
    expect(owed.last.$1.id, 'opening:lent');
    await show(tester, 360, 1, height: 800, book: ledger);
    await go(tester, ['更多', '代墊與借貸']);
    final label = find.bySemanticsLabel(RegExp('^代墊朋友，欠你'));
    expect(label, findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^代墊朋友.*沒有欠款')), findsNothing);
  });

  testWidgets('收回 on a person\'s row, saved, brings back all they owe and '
      'puts them under 已結清, whose page opens theirs', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 1400, book: ledger);
    await go(tester, ['更多', '代墊與借貸']);
    expect(find.textContaining('已結清'), findsNothing);
    await go(tester, ['收回 代墊朋友']);
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    final back = ledger.entries.all.last;
    expect((back.account, back.to, back.amount), ('lent', 'bank', 3200));
    expect(ledger.balanceService.balance('lent'), 0);
    expect(find.bySemanticsLabel(RegExp('^代墊朋友')), findsNothing);
    await go(tester, ['已結清 1 人', '代墊朋友']);
    expect(find.text('沒有待收回的'), findsOneWidget);
  });

  testWidgets('幫某人付錢 for someone new adds them and records what is '
      'paid as theirs', (tester) async {
    final ledger = demoLedger();
    await show(tester, 360, 1, height: 1400, book: ledger);
    await go(tester, ['更多', '代墊與借貸', '幫某人付錢', '新增對象']);
    await tester.enterText(find.byKey(Keys.askedText), '小明');
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('金額'));
    await tester.pumpAndSettle();
    for (final key in ['2', '5', '0', '完成']) {
      await tester.tap(find.byKey(Keys.calc(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(Keys.save));
    await tester.pumpAndSettle();
    final added = ledger.accounts.open.singleWhere((a) => a.name == '小明');
    expect(added.kind, AccountKind.receivable);
    expect(ledger.balanceService.balance(added.id), 250);
    expect(find.bySemanticsLabel(RegExp('^小明，欠你 250 元')), findsOneWidget);
    // 3,200 of the friend's and 250 of theirs.
    expect(find.text('3,450'), findsOneWidget);
  });
}
