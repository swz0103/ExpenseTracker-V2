import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/preview_services.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/platform_services.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart' show loadFonts;

/// The tour over a new book's 總覽, to a screen reader and on screen
/// (A11Y-04, UX-03): it is a dialog of its own, so the page under the dim
/// is not read; what is read is its card, the line first, then the small
/// one, then 略過 and 下一步; and 略過 sits in the card, not on 下個月
/// at the page's top right. So from the moment it is laid over the page,
/// before its card has come in, and while the light moves between stops,
/// when the card a reader is on stays read (review 128); once it ends,
/// the page reads again.
void main() {
  setUpAll(loadFonts);

  Future<void> showTour(WidgetTester tester, {bool settle = true}) async {
    final preferences = SavedChoices();
    final ledger = demoLedger();
    final stand = previewServices(preferences, ledger: () => ledger);
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: AppShell(
          ledger: ledger,
          tour: true,
          services: PlatformServices(
            preferences: preferences,
            notifier: stand.notifier,
            privacy: stand.privacy,
            market: stand.market,
            backupManager: stand.backupManager,
            captures: stand.captures,
          ),
        ),
      ),
    );
    if (!settle) return;
    // The tour waits for the page under it to come in.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  /// Every name a screen reader reads, in the order it reads them.
  List<String> readOrder(WidgetTester tester) {
    var root = tester.getSemantics(find.byType(AppShell));
    while (root.parent != null) {
      root = root.parent!;
    }
    final said = <String>[];
    void walk(SemanticsNode node) {
      final data = node.getSemanticsData();
      for (final words in [data.label, data.tooltip]) {
        if (words.trim().isNotEmpty) said.add(words.trim());
      }
      node
          .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
          .forEach(walk);
    }

    walk(root);
    return said;
  }

  testWidgets('the tour is all a screen reader reads, its card in order', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await showTour(tester);
    final said = readOrder(tester);
    int at(String words) => said.indexWhere((s) => s.contains(words));

    // Nothing of 總覽 under the dim: not its month, not its tabs.
    for (final under in ['下個月', '首頁', '紀錄', '本月結餘']) {
      expect(at(under), -1, reason: '「$under」 read under the tour: $said');
    }
    final title = at('記一筆從這裡開始');
    final detail = at('支出、收入、轉帳都從這顆記');
    final skip = at('略過');
    final next = at('下一步');
    expect([title, detail, skip, next], everyElement(isNonNegative));
    expect(title, 0, reason: 'the card is read first: $said');
    expect(
      said.where((s) => s.contains('記一筆從這裡開始')),
      hasLength(1),
      reason: 'the line read once: $said',
    );
    expect(title, lessThanOrEqualTo(detail));
    expect(detail, lessThan(skip));
    expect(skip, lessThan(next));

    // A dialog of its own, named by its line.
    final card = find.semantics.byPredicate(
      (n) => n.flagsCollection.scopesRoute && n.flagsCollection.namesRoute,
    );
    expect(card.evaluate(), hasLength(1));
    semantics.dispose();
  });

  const page = ['下個月', '首頁', '紀錄', '本月結餘'];

  testWidgets('before its card comes in, the page under the dim is not '
      'read', (tester) async {
    final semantics = tester.ensureSemantics();
    await showTour(tester, settle: false);
    for (final ms in [0, 100, 300, 380, 450]) {
      await tester.pump(Duration(milliseconds: ms == 0 ? 0 : 50));
      final said = readOrder(tester);
      for (final under in page) {
        expect(
          said.where((s) => s.contains(under)),
          isEmpty,
          reason: '「$under」 read under the tour at about $ms ms: $said',
        );
      }
    }
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  testWidgets('while the light moves, the card is read, and 下一步 is the '
      'same button a reader was on', (tester) async {
    final semantics = tester.ensureSemantics();
    await showTour(tester);
    final before = tester.getSemantics(find.byTooltip('下一步')).id;
    await tester.tap(find.byTooltip('下一步'));
    for (var ms = 0; ms <= 800; ms += 100) {
      await tester.pump(const Duration(milliseconds: 100));
      final said = readOrder(tester);
      expect(said, contains('略過'), reason: 'at +$ms ms: $said');
      expect(
        said.where((s) => s.contains('下一步') || s.contains('開始')),
        isNotEmpty,
        reason: 'at +$ms ms: $said',
      );
      for (final under in page) {
        expect(said.where((s) => s.contains(under)), isEmpty);
      }
    }
    await tester.pumpAndSettle();
    final after = tester.getSemantics(find.byTooltip('下一步')).id;
    expect(after, before, reason: 'a new node: the reader lost its place');
    expect(readOrder(tester).first, isNot(contains('記一筆從這裡開始')));
    semantics.dispose();
  });

  testWidgets('after 略過 the page reads again', (tester) async {
    final semantics = tester.ensureSemantics();
    await showTour(tester);
    await tester.tap(find.byKey(Keys.skipTour));
    await tester.pumpAndSettle();
    final said = readOrder(tester);
    expect(said.where((s) => s.contains('本月結餘')), isNotEmpty);
    expect(said.where((s) => s.contains('略過')), isEmpty);
    semantics.dispose();
  });

  testWidgets('略過 lies in the card, clear of the month', (tester) async {
    await showTour(tester);
    final skip = tester.getRect(find.byKey(Keys.skipTour));
    final next = tester.getRect(find.byTooltip('下一步'));
    final card = tester.getRect(find.byKey(Keys.tourCard));
    expect(
      card.contains(skip.topLeft) && card.contains(skip.bottomRight),
      isTrue,
      reason: '略過 $skip outside the card $card',
    );
    expect(skip.overlaps(next), isFalse);
    final month = tester.getRect(find.byType(PeriodSwitch));
    expect(skip.overlaps(month), isFalse, reason: '略過 $skip on $month');
  });
}
