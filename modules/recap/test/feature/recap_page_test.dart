import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_recap/src/feature/recap_page.dart';
import 'package:ledger_recap/src/model/recap_reads.dart';
import 'package:shell/book.dart';

import '../support/fake_frame.dart';
import '../support/screen.dart';

void main() {
  late FakeFrame frame;
  final kept = <String>[];

  Future<void> show(
    WidgetTester tester,
    List<Entry> entries, {
    List<RecapGoal> goals = const [],
    FakeFrame? on,
  }) {
    frame = on ?? FakeFrame();
    kept.clear();
    return onScreen(
      tester,
      RecapPage(
        page: PageContext(book: frame, edits: frame, nav: frame),
        reads: FakeReads(entries, goals: goals),
        looks: looksOf(kept),
        month: month,
      ),
    );
  }

  final entries = [earned(5000), spent(3, 1234)];

  Future<void> press(WidgetTester tester, String tooltip) async {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
  }

  /// Presses 存成圖片 and waits, in real time, for the picture to be drawn
  /// and handed over.
  Future<void> savePicture(WidgetTester tester) async {
    final before = frame.tries;
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('存成圖片'));
      final waited = Stopwatch()..start();
      while (frame.tries == before && waited.elapsed.inSeconds < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    expect(frame.tries, before + 1);
    await tester.pumpAndSettle();
  }

  testWidgets('a card at a time, turned by the arrows or a swipe', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, entries, goals: [goalOf()]);
    expect(find.text('9 月回顧'), findsOneWidget);
    expect(find.text('存下多少'), findsOneWidget);
    expect(find.bySemanticsLabel('第 1 張，共 3 張'), findsOneWidget);
    IconButton arrow(String tooltip) => tester.widget(
      find.ancestor(
        of: find.byTooltip(tooltip),
        matching: find.byType(IconButton),
      ),
    );
    expect(arrow('上一張').onPressed, isNull);
    await press(tester, '下一張');
    expect(find.text('最多花在'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('存錢目標'), findsOneWidget);
    expect(find.bySemanticsLabel('第 3 張，共 3 張'), findsOneWidget);
    expect(arrow('下一張').onPressed, isNull);
    await press(tester, '上一張');
    expect(find.text('最多花在'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the eye hides the amounts of these cards alone', (tester) async {
    await show(tester, entries);
    expect(find.text('3,766'), findsOneWidget);
    await press(tester, '隱藏金額');
    expect(find.text('3,766'), findsNothing);
    await press(tester, '顯示金額');
    expect(find.text('3,766'), findsOneWidget);
    // Hidden in the app, there is nothing here to show them with.
    frame.hide();
    await tester.pumpAndSettle();
    expect(find.text('3,766'), findsNothing);
    expect(find.byTooltip('顯示金額'), findsNothing);
    expect(find.byTooltip('隱藏金額'), findsNothing);
  });

  testWidgets('the card shown is kept as a picture named by it', (
    tester,
  ) async {
    await show(tester, entries);
    await press(tester, '下一張');
    await savePicture(tester);
    expect(frame.saved.keys, ['Extra記帳-2026-09-最多花在.png']);
    // The mark every PNG starts with.
    expect(frame.saved.values.single.take(4), [0x89, 0x50, 0x4E, 0x47]);
    expect(find.text('已存成圖片'), findsOneWidget);
  });

  testWidgets('one given up says nothing; one that failed says so and is '
      'kept in the log', (tester) async {
    await show(tester, entries);
    frame.keeps = false;
    await savePicture(tester);
    expect(find.text('已存成圖片'), findsNothing);
    frame.fails = StateError('滿了');
    await savePicture(tester);
    expect(find.text('沒有存成圖片，請再試一次'), findsOneWidget);
    expect(kept.single, startsWith('存成圖片'));
  });

  testWidgets('every card is kept under its own name, turned at once when '
      'the person asks for less motion', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await show(
      tester,
      [
        ...entries,
        spent(5, 90, merchant: '全聯'),
        spent(6, 90, merchant: '全聯'),
        spent(6, 90, month: 8),
      ],
      goals: [goalOf()],
    );
    const cards = ['存下多少', '最多花在', '最常去', '跟上月比', '存錢目標'];
    for (var i = 0; i < cards.length; i++) {
      await savePicture(tester);
      if (i == cards.length - 1) break;
      // The note over the arrows goes by itself.
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('下一張'));
      // The next card is there on the very next frame.
      await tester.pump();
      await tester.pump();
      expect(find.text(cards[i]), findsNothing);
      expect(find.text(cards[i + 1]), findsOneWidget);
    }
    expect(frame.saved.keys, [
      for (final card in cards) 'Extra記帳-2026-09-$card.png',
    ]);
  });

  testWidgets('no picture where files cannot be saved', (tester) async {
    await show(tester, entries, on: FakeFrame(canSave: false));
    expect(find.byTooltip('存成圖片'), findsNothing);
  });

  testWidgets('a month with nothing says so, with the way back', (
    tester,
  ) async {
    await show(tester, const []);
    expect(find.text('這個月還沒有紀錄可以回顧'), findsOneWidget);
    expect(find.byTooltip('下一張'), findsNothing);
    expect(find.byTooltip('存成圖片'), findsNothing);
    await tester.tap(find.byTooltip('返回'));
    expect(frame.asked, ['back']);
  });

  testWidgets('a card gone from the end leaves the one before it', (
    tester,
  ) async {
    final goals = [goalOf()];
    await show(tester, [...entries], goals: goals);
    await press(tester, '下一張');
    await press(tester, '下一張');
    expect(find.text('存錢目標'), findsOneWidget);
    goals.clear();
    frame.changed();
    await tester.pumpAndSettle();
    expect(find.text('最多花在'), findsOneWidget);
    await savePicture(tester);
    expect(frame.saved.keys, ['Extra記帳-2026-09-最多花在.png']);
  });
}
