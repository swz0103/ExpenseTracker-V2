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
          onSkip: () => done.add('skip'),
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
}
