import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart';

/// What the pages of 過往投資 keep, tell and read through their scope.
void main() {
  late BuildContext context;
  Future<void> on(WidgetTester tester) => onScreen(
    tester,
    Builder(
      builder: (found) {
        context = found;
        return const SizedBox.expand();
      },
    ),
  );

  testWidgets('a change kept gives what takes it back, told with 復原', (
    tester,
  ) async {
    await on(tester);
    final book = FakeInvestments(entries: []);
    final scope = scopeOf(book);
    final undo = scope.keep(context, [past('a')])!;
    expect(book.entries.single.id, 'a');
    scope.tell(context, '加了一筆', undo);
    await tester.pumpAndSettle();
    expect(find.text('加了一筆'), findsOneWidget);
    await tapOn(tester, '復原');
    expect(book.entries, isEmpty);
  });

  testWidgets('a change the book refuses is said and gives nothing', (
    tester,
  ) async {
    await on(tester);
    final book = FakeInvestments(entries: [])..past.refusal = '持股不夠賣';
    expect(scopeOf(book).keep(context, [past('a')]), isNull);
    await tester.pumpAndSettle();
    expect(find.text('持股不夠賣'), findsOneWidget);
    expect(book.entries, isEmpty);
  });

  test('names that cannot be had are none, and noted', () async {
    final book = FakeInvestments(entries: []);
    expect((await scopeOf(book).names()).names, isNotEmpty);
    book.past.namesFail = const SocketException('offline');
    expect((await scopeOf(book).names()).names, isEmpty);
    expect(book.recorded, ['讀取股票名稱']);
  });
}
