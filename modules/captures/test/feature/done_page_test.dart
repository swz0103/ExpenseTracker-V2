import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/done_page.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/screen.dart';

void main() {
  Future<FakeFrame> show(WidgetTester tester, FakeBook book) async {
    final frame = FakeFrame(book);
    await onScreen(
      tester,
      CapturesDonePage(scope: scopeOf(book, frame: frame)),
    );
    return frame;
  }

  testWidgets('one left out is put back to wait, and 復原 leaves it out', (
    tester,
  ) async {
    final book = FakeBook([captureOf('a', state: CaptureState.ignored)]);
    final frame = await show(tester, book);
    expect(find.text('昨天 10:24 · 國泰世華通知', findRichText: true), findsOneWidget);
    await tester.tap(find.text('放回'));
    await tester.pumpAndSettle();
    expect(book.stateOf('a'), CaptureState.waiting);
    expect(find.text('還沒有處理過的'), findsOneWidget);
    expect(find.text('已放回通知匣'), findsOneWidget);
    await tester.tap(find.text('復原'));
    await tester.pumpAndSettle();
    expect(book.stateOf('a'), CaptureState.ignored);
    await tester.tap(find.byTooltip('返回'));
    expect(frame.asked, ['back']);
  });

  testWidgets('one booked opens its record, as it stands there now', (
    tester,
  ) async {
    final capture = captureOf('a', state: CaptureState.booked);
    final changed = Entry(
      id: capture.entryId,
      date: DateTime.utc(2026, 12, 20),
      type: EntryType.expense,
      amount: 80,
      account: 'cube',
      category: '飲食',
      merchant: '豆漿店',
    );
    final frame = await show(tester, FakeBook([capture], [changed]));
    expect(find.text('放回'), findsNothing);
    expect(find.text('−80'), findsOneWidget);
    await tester.tap(find.text('豆漿店'));
    expect(frame.asked, ['show capture-a']);
  });

  testWidgets('a message left out tells no figure while amounts are hidden', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final book = FakeBook([
      captureOf(
        'a',
        amount: 0,
        merchant: '',
        text: '消費 980 元在某店',
        state: CaptureState.ignored,
      ),
    ]);
    await onScreen(
      tester,
      CapturesDonePage(
        scope: scopeOf(book, frame: FakeFrame(book)..amountsHidden = true),
      ),
    );
    expect(find.textContaining('980', findRichText: true), findsNothing);
    expect(find.bySemanticsLabel(RegExp('980')), findsNothing);
    expect(find.textContaining('在某店', findRichText: true), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a screen reader hears which it was: booked or left out', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      FakeBook([
        captureOf('a', state: CaptureState.ignored),
        captureOf('b', amount: 0, text: '原文', state: CaptureState.ignored),
      ]),
    );
    expect(
      find.bySemanticsLabel(RegExp('^早餐店，.*75.*，昨天 10:24，已略過，國泰世華通知')),
      findsOneWidget,
    );
    // No amount is told of one that could not be read.
    expect(
      find.bySemanticsLabel(RegExp(r'^早餐店，昨天 10:24，已略過，原文$')),
      findsOneWidget,
    );
    handle.dispose();
  });
}
