import 'package:design/design_system.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/platform/preferences.dart';
import 'package:expense_tracker/src/features/settings/ui/preferences_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('高對比 is turned on under the looks, and the card says so', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final preferences = Preferences();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: preferences.watch(const {PreferenceTopic.look}),
              builder: (context, _) => AppearanceSection(
                preferences: preferences,
                overviewCards: const [],
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('跟著手機'), findsOneWidget);
    await tester.tap(
      find.ancestor(of: find.text('外觀'), matching: find.byType(SettingCard)),
    );
    await tester.pumpAndSettle();
    expect(find.text('灰字更深、線更清楚'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('look:high-contrast')));
    await tester.pumpAndSettle();
    expect(preferences.highContrast, isTrue);
    expect(find.text('跟著手機 · 高對比'), findsOneWidget);
  });
}
