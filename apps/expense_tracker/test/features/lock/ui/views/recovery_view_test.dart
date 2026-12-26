import 'package:design/keys.dart';
import 'package:expense_tracker/src/features/lock/ui/views/recovery_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/places.dart';

void main() {
  late List<String> pressed;
  late TextEditingController code;

  setUp(() {
    pressed = [];
    code = TextEditingController();
  });
  tearDown(() => code.dispose());

  Future<void> show(
    WidgetTester tester, {
    bool busy = false,
    bool canGoBack = true,
    bool passphrase = false,
    String? problem,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecoveryView(
            code: code,
            busy: busy,
            passphrase: passphrase,
            problem: problem,
            onSubmit: () => pressed.add('submit'),
            onPassword: () => pressed.add('password'),
            onBack: canGoBack ? () => pressed.add('back') : null,
          ),
        ),
      ),
    );
    // Busy turns a spinner, which never settles.
    busy ? await tester.pump() : await tester.pumpAndSettle();
  }

  testWidgets('a passphrase is hidden until the eye shows it, and 打開 opens '
      'with it (review 22 finding 4)', (tester) async {
    await show(tester, passphrase: true);
    expect(find.text('輸入救援碼或備份密碼'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'correct horse');
    bool obscured() =>
        tester.widget<TextField>(find.byType(TextField)).obscureText;
    expect(obscured(), isTrue);
    await tester.tap(find.bySemanticsLabel('顯示救援碼或備份密碼'));
    await tester.pump();
    expect(obscured(), isFalse);
    expect(code.text, 'correct horse');
    await go(tester, ['打開']);
    expect(pressed, ['submit']);
  });

  testWidgets('a code is shown in its groups, as it is on paper', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('輸入救援碼'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'etr1-7kq4');
    await tester.pump();
    expect(code.text, 'ETR1 7KQ4');
    expect(find.text('還差 13 組'), findsOneWidget);
  });

  testWidgets('Enter on the keyboard opens as 打開 does', (tester) async {
    await show(tester);
    await tester.enterText(find.byType(TextField), 'ABCD');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    expect(pressed, ['submit']);
  });

  testWidgets('改用密碼 and back each say where to go', (tester) async {
    await show(tester);
    await go(tester, ['改用密碼']);
    await tester.tap(find.byKey(Keys.back));
    expect(pressed, ['password', 'back']);
  });

  testWidgets('with nowhere to go back to, there is no back', (tester) async {
    await show(tester, canGoBack: false);
    expect(find.byKey(Keys.back), findsNothing);
  });

  testWidgets('while it opens, nothing can be pressed twice', (tester) async {
    await show(tester, busy: true);
    final links = tester.widgetList<TextButton>(find.byType(TextButton));
    // 改用密碼 and 返回; 貼上 only fills the field.
    expect(links.where((b) => b.onPressed == null), hasLength(2));
  });

  testWidgets('a problem is shown under the field', (tester) async {
    await show(tester, problem: '救援碼不對');
    expect(find.text('救援碼不對'), findsOneWidget);
  });
}
