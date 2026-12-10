import 'package:expense_tracker/src/features/lock/ui/views/welcome_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/android_text_scale.dart';
import '../../../../support/places.dart' show loadFonts;

void main() {
  setUpAll(loadFonts);

  Future<void> show(WidgetTester tester, {bool large = false}) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: large
                ? const AndroidTextScaler200()
                : TextScaler.noScaling,
          ),
          child: child!,
        ),
        home: WelcomeView(
          busy: false,
          onStart: () {},
          onRestore: () {},
          animate: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('UX-12: the first screen says what the app is', (tester) async {
    await show(tester);
    expect(find.text('資料只存在這支手機，整本加密，不用註冊帳號'), findsOneWidget);
  });

  testWidgets('UX-12: with doubled text on a small phone, it still fits', (
    tester,
  ) async {
    await show(tester, large: true);
    expect(tester.takeException(), isNull);
    expect(find.text('資料只存在這支手機，整本加密，不用註冊帳號'), findsOneWidget);
  });
}
