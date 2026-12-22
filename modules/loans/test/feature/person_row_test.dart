import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/src/feature/person_row.dart';

import '../support/fake_book.dart';

void main() {
  PersonRow row({
    String name = 'Amy',
    List<String> lines = const ['欠你 1,200', '最久 3 天'],
    VoidCallback? onTap,
    VoidCallback? onCollect,
  }) => PersonRow(
    name: name,
    lines: lines,
    spoken: const ['欠你 1,200 元', '最久 3 天'],
    onTap: onTap ?? () {},
    action: onCollect == null
        ? null
        : (word: '收回', spoken: '收回 $name 欠的錢', onTap: onCollect),
  );

  Widget at(double width, double text, Widget child) => MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(text)),
    child: onPhone(
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, child: child),
      ),
    ),
  );

  testWidgets('the row opens the person and 收回 collects, each read apart', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final asked = <String>[];
    await tester.pumpWidget(
      onPhone(
        row(
          onTap: () => asked.add('open'),
          onCollect: () => asked.add('collect'),
        ),
      ),
    );
    expect(find.text('A'), findsOneWidget);
    expect(find.text('欠你 1,200 · 最久 3 天'), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('Amy，欠你 1,200 元，最久 3 天'));
    tester.semantics.tap(find.semantics.byLabel('收回 Amy 欠的錢'));
    await tester.pumpAndSettle();
    expect(asked, ['open', 'collect']);
    // Neither the initial nor the words are read again.
    expect(find.bySemanticsLabel('A'), findsNothing);
    expect(find.bySemanticsLabel('收回'), findsNothing);
    semantics.dispose();
  });

  testWidgets('nothing to collect, no 收回', (tester) async {
    await tester.pumpWidget(onPhone(row(lines: const ['上次往來 10/1'])));
    expect(find.text('收回'), findsNothing);
  });

  testWidgets('too long for one line, what is said takes a line each', (
    tester,
  ) async {
    await tester.pumpWidget(
      at(
        280,
        1,
        row(lines: const ['欠你 USD 12,345.00', '最久 1,234 天'], onCollect: () {}),
      ),
    );
    final owed = tester.getRect(find.text('欠你 USD 12,345.00'));
    final age = tester.getRect(find.text('最久 1,234 天'));
    expect(age.top, greaterThanOrEqualTo(owed.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('with large text 收回 goes under the words', (tester) async {
    await tester.pumpWidget(at(280, 2, row(onCollect: () {})));
    final name = tester.getRect(find.text('Amy'));
    final collect = tester.getRect(find.text('收回'));
    expect(collect.top, greaterThanOrEqualTo(name.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a name with nothing in it still has a mark', (tester) async {
    await tester.pumpWidget(onPhone(const PersonInitial(' ')));
    expect(find.text('?'), findsOneWidget);
  });
}
