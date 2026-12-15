import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/messages/trade_messages.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/features/overview/forms/overview_cards.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 總覽's two cards of 外觀與操作, which 總覽 draws and app/ hands to the
/// settings (rule A2, review 138 R138-4).
void main() {
  late OverviewSettings overview;
  setUp(() => overview = OverviewSettings());

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: overview.watch(const {OverviewTopic.homeWidget}),
            builder: (context, _) => CardGrid(overviewCards(overview)),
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
    await tester.tap(find.text(AppearanceWords.homeWidget));
    await tester.pumpAndSettle();
    for (final f in WidgetFigures.values) {
      expect(find.text(f.label), findsWidgets, reason: f.name);
    }
    await tester.tap(find.text(WidgetFigures.percent.label).last);
    await tester.pumpAndSettle();
    expect(overview.widgetFigures, WidgetFigures.percent);
  });

  testWidgets('the blocks card opens 總覽\'s editor', (tester) async {
    await show(tester);
    expect(find.text(AppearanceWords.blocksDetail), findsOneWidget);
    await tester.tap(find.text(AppearanceWords.blocks));
    await tester.pumpAndSettle();
    expect(find.text('調整總覽'), findsOneWidget);
  });
}
