import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/src/feature/debt_record.dart';

import '../support/fake_book.dart';

void main() {
  DebtRecord record({String amount = '800', VoidCallback? onTap}) => DebtRecord(
    glyph: Glyph.add,
    color: ToolColors.loans,
    title: '午餐',
    details: const ['9/4 · 未收回'],
    tag: const Text('30 天'),
    amount: amount,
    spoken: '$amount 元',
    onTap: onTap,
    line: (above: false, below: true),
  );

  bool under(WidgetTester tester, String amount) =>
      tester.getRect(find.text(amount)).top >=
      tester.getRect(find.text('9/4 · 未收回')).bottom;

  testWidgets('an amount beside its words, read with them in one breath', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var opened = 0;
    await tester.pumpWidget(onPhone(record(onTap: () => opened++)));
    expect(under(tester, '800'), isFalse);
    expect(find.bySemanticsLabel('午餐\n9/4 · 未收回\n800 元\n30 天'), findsOneWidget);
    await tester.tap(find.text('午餐'));
    expect(opened, 1);
    semantics.dispose();
  });

  testWidgets('a large amount, or any with large text, goes under the '
      'words', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(onPhone(record(amount: 'USD 1,234,567.00')));
    expect(under(tester, 'USD 1,234,567.00'), isTrue);
    // Its tag with it, not beside the words.
    expect(
      tester.getRect(find.text('30 天')).top,
      greaterThanOrEqualTo(tester.getRect(find.text('9/4 · 未收回')).bottom),
    );
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 800),
          textScaler: TextScaler.linear(1.5),
        ),
        child: onPhone(record()),
      ),
    );
    expect(under(tester, '800'), isTrue);
    expect(tester.takeException(), isNull);
  });

  test('a list of them: the words of none, or a row each on one line', () {
    expect(
      debtRecords(0, (_, _) => throw StateError('none'), empty: '').count,
      1,
    );
    final lines = <({bool above, bool below})>[];
    final run = debtRecords(3, (_, line) {
      lines.add(line);
      return const SizedBox();
    }, empty: '');
    for (var i = 0; i < run.count; i++) {
      run.build(i);
    }
    expect(lines, [
      (above: false, below: true),
      (above: true, below: true),
      (above: true, below: false),
    ]);
  });
}
