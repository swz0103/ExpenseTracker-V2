import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/calc/capture_groups.dart';
import 'package:ledger_captures/src/feature/capture_group_card.dart';

import '../support/screen.dart';

void main() {
  final done = <String>[];

  Future<void> show(
    WidgetTester tester,
    FakeBook book, {
    bool hidden = false,
    bool whole = true,
  }) async {
    done.clear();
    await onScreen(
      tester,
      SingleChildScrollView(
        child: CaptureGroupCard(
          scope: scopeOf(book, frame: FakeFrame(book)..amountsHidden = hidden),
          group: groupsOf(draftsOf(book)).single,
          ticked: const {'a'},
          onTick: (d) => done.add('tick ${d.capture.id}'),
          onOpen: (d) => done.add('open ${d.capture.id}'),
          onPickCard: () => done.add('pick'),
          onPickPayer: () => done.add('payer'),
          onSkip: () => done.add('skip'),
          onAll: whole ? null : () => done.add('all'),
        ),
      ),
    );
  }

  testWidgets('a row for each on the card, with its tick', (tester) async {
    await show(
      tester,
      FakeBook([captureOf('a'), captureOf('b', amount: 1200, merchant: '')]),
    );
    expect(find.text('日常卡'), findsOneWidget);
    expect(find.text('−75'), findsOneWidget);
    expect(find.text('−1,200'), findsOneWidget);
    expect(find.text('沒寫商家'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    await tester.tap(tickOf('b'));
    await tester.tap(find.text('早餐店'));
    expect(done, ['tick b', 'open a']);
  });

  testWidgets('amounts hidden are not read out either', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, FakeBook([captureOf('a')]), hidden: true);
    expect(find.textContaining('75'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('75')), findsNothing);
    handle.dispose();
  });

  testWidgets('nor is a figure of a message that could not be read', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      FakeBook([captureOf('a', amount: 0, merchant: '', text: '消費 980 元在某店')]),
      hidden: true,
    );
    expect(find.textContaining('980', findRichText: true), findsNothing);
    expect(find.bySemanticsLabel(RegExp('980')), findsNothing);
    expect(find.textContaining('在某店', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('在某店，金額已隱藏')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('what is to be looked at first is said, and read out', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      FakeBook([captureOf('a', unverified: true)], [written('e')]),
    );
    expect(
      find.textContaining('未驗證 · 像是記過了', findRichText: true),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('，未驗證，像是記過了\$')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('digits of no card ask which card it is', (tester) async {
    await show(tester, FakeBook([captureOf('a', lastFour: '5678')]));
    expect(find.text('末四碼 5678'), findsOneWidget);
    await tester.tap(find.text('選卡片'));
    expect(done, ['pick']);
  });

  testWidgets('with no digits there is no card to tell it by: left out, or '
      'opened', (tester) async {
    await show(tester, FakeBook([captureOf('a', lastFour: null)]));
    expect(find.text('沒寫哪張卡'), findsOneWidget);
    await tester.tap(find.text('都略過'));
    await tester.tap(find.text('早餐店'));
    expect(done, ['skip', 'open a']);
  });

  testWidgets('the e-invoices ask for what pays them, and say it once it is '
      'known', (tester) async {
    final handle = tester.ensureSemantics();
    final book = FakeBook([invoiced('i')]);
    await show(tester, book);
    expect(find.text('電子發票'), findsOneWidget);
    expect(find.textContaining('昨天', findRichText: true), findsOneWidget);
    expect(find.textContaining(':', findRichText: true), findsNothing);
    expect(tickOf('i'), findsNothing);
    await tester.tap(find.text('選帳戶'));
    book.lastPayer = 'cash';
    await show(tester, book);
    expect(tickOf('i'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('付款帳戶，現金'));
    expect(done, ['payer']);
    handle.dispose();
  });

  testWidgets('a long group begins with a few, the rest one tap away', (
    tester,
  ) async {
    FakeBook of(int count) =>
        FakeBook([for (var i = 0; i < count; i++) invoiced('i$i')])
          ..lastPayer = 'cash';
    int rows() => tester.widgetList(find.textContaining('早餐店')).length;
    await show(tester, of(9), whole: false);
    expect(rows(), CaptureGroupCard.few);
    await tester.tap(find.text('看全部 9 筆'));
    expect(done, ['all']);
    await show(tester, of(9));
    expect(rows(), 9);
    await show(tester, of(8), whole: false);
    expect(rows(), 8);
    expect(find.textContaining('看全部'), findsNothing);
  });
}
