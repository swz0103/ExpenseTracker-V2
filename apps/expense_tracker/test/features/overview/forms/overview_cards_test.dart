import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/messages/trade_messages.dart';
import 'package:expense_tracker/src/core/messages/widget_messages.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/features/overview/forms/overview_cards.dart';
import 'package:expense_tracker/src/features/overview/forms/widget_face.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// 總覽's two cards of 外觀與操作, which 總覽 draws and app/ hands to the
/// settings (rule A2, review 138 R138-4).
void main() {
  late OverviewSettings overview;
  setUp(() => overview = OverviewSettings());

  Future<void> show(
    WidgetTester tester, {
    Future<bool> Function(HomeWidgetKind kind)? pinWidget,
  }) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: overview.watch(const {OverviewTopic.homeWidget}),
            builder: (context, _) =>
                CardGrid(overviewCards(overview, pinWidget: pinWidget)),
          ),
        ),
      ),
    );
  }

  testWidgets('the widget card says the choice and keeps another', (
    tester,
  ) async {
    await show(tester);
    expect(find.byType(SettingCard), findsNWidgets(2));
    expect(find.text(WidgetFigures.off.label), findsOneWidget);
    await go(tester, [AppearanceWords.homeWidget]);
    for (final f in WidgetFigures.values) {
      expect(find.text(f.label), findsWidgets, reason: f.name);
    }
    // One sample, of the choice as it is.
    Finder sample(String words) =>
        find.descendant(of: find.byType(WidgetRow), matching: find.text(words));
    expect(find.byType(WidgetRow), findsOneWidget);
    expect(sample(AppearanceWords.sampleUsed), findsNothing);
    await go(tester, ['^${WidgetFigures.percent.label}']);
    expect(overview.widgetFigures, WidgetFigures.percent);
    expect(sample(AppearanceWords.sampleUsed), findsOneWidget);
  });

  testWidgets('who can see the widget is said whole, not cut at a line', (
    tester,
  ) async {
    await loadFonts();
    await show(tester);
    await go(tester, [AppearanceWords.homeWidget]);
    final said = find.text(AppearanceWords.homeWidgetDetail);
    final words = tester.renderObject<RenderParagraph>(
      find.descendant(of: said, matching: find.byType(RichText)),
    );
    expect(words.didExceedMaxLines, isFalse);
    expect(words.maxLines, isNull);
  });

  testWidgets('every widget can be put on the home screen from here', (
    tester,
  ) async {
    final asked = <HomeWidgetKind>[];
    await show(
      tester,
      pinWidget: (kind) async {
        asked.add(kind);
        return true;
      },
    );
    await go(tester, [AppearanceWords.homeWidget]);
    for (final kind in HomeWidgetKind.values) {
      // What it shows is read out; its name says it on the screen.
      expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(kind.about))),
        findsOneWidget,
        reason: kind.name,
      );
      final row = find.byKey(Keys.placeWidget(kind.name));
      await tester.ensureVisible(row);
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    expect(asked, HomeWidgetKind.values);
    expect(find.text(WidgetWords.placeByHand), findsNothing);
  });

  testWidgets('where the phone cannot, it says how by hand', (tester) async {
    await show(tester, pinWidget: (_) async => false);
    await go(tester, [AppearanceWords.homeWidget]);
    final row = find.byKey(Keys.placeWidget(HomeWidgetKind.today.name));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text(WidgetWords.placeByHand), findsOneWidget);
  });

  testWidgets('the blocks card opens 總覽\'s editor', (tester) async {
    await show(tester);
    expect(find.text(AppearanceWords.blocksDetail), findsOneWidget);
    await go(tester, [AppearanceWords.blocks]);
    expect(find.text('調整首頁'), findsOneWidget);
  });
}
