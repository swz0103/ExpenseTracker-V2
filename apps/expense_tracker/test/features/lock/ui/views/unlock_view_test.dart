import 'package:design/keys.dart';
import 'package:design/spacing.dart';
import 'package:expense_tracker/src/features/lock/ui/views/password_dots.dart';
import 'package:expense_tracker/src/features/lock/ui/views/unlock_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/android_text_scale.dart';
import '../../../../support/places.dart' show loadFonts;

void main() {
  setUpAll(loadFonts);

  final password = TextEditingController();
  tearDownAll(password.dispose);

  Widget view({double? scale, String? problem, String? waiting}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: scale == null
            ? TextScaler.noScaling
            : const AndroidTextScaler200(),
      ),
      child: child!,
    ),
    home: UnlockView(
      password: password,
      busy: false,
      problem: problem,
      waiting: waiting,
      onSubmit: () {},
      onRecovery: () {},
    ),
  );

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    double width = 400,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(page);
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('a screen reader finds the password field, labelled', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(tester, view());
    final node = tester.getSemantics(find.bySemanticsLabel('帳本密碼'));
    expect(node.flagsCollection.isTextField, isTrue);
    expect(node.flagsCollection.isObscured, isTrue);
    handle.dispose();
  });

  testWidgets('the keyboard learns nothing typed', (tester) async {
    await show(tester, view());
    final typed = tester.widget<TextField>(find.byType(TextField));
    expect(typed.enableIMEPersonalizedLearning, isFalse);
    expect(typed.keyboardType, TextInputType.visiblePassword);
    expect(typed.enableSuggestions, isFalse);
    expect(typed.autocorrect, isFalse);
  });

  testWidgets('the name is read once', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, view());
    expect(find.bySemanticsLabel('Extra 記帳'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('忘記密碼？ is at least 48 dp high and every target is named', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(tester, view());
    final forgot = tester.getSize(find.widgetWithText(TextButton, '忘記密碼？'));
    expect(forgot.height, greaterThanOrEqualTo(Space.target));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('a wait is said once when it begins, not each second, and its '
      'end is said', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, view());
    await tester.pumpWidget(view(waiting: '請等 30 秒再試'));
    await tester.pump();
    expect(find.bySemanticsLabel('請等 30 秒再試'), findsOneWidget);
    // The countdown moves on: what is read out stays what it was.
    await tester.pumpWidget(view(waiting: '請等 29 秒再試'));
    await tester.pump();
    expect(find.bySemanticsLabel('請等 30 秒再試'), findsOneWidget);
    expect(find.bySemanticsLabel('請等 29 秒再試'), findsNothing);
    // It ends.
    await tester.pumpWidget(view());
    await tester.pump();
    expect(find.bySemanticsLabel('可以再輸入密碼了'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a wrong password is announced as a live region', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, view());
    await tester.pumpWidget(view(problem: '密碼不正確'));
    await tester.pump();
    final node = tester.getSemantics(find.bySemanticsLabel('密碼不正確'));
    expect(node.flagsCollection.isLiveRegion, isTrue);
    handle.dispose();
  });

  for (final width in [320.0, 360.0]) {
    testWidgets('at ${width.toInt()} dp a full box of dots, doubled text and '
        'a long problem fit', (tester) async {
      password.text = 'x' * 20;
      addTearDown(password.clear);
      await show(
        tester,
        view(scale: 2.0, problem: '輸入錯誤太多次，請等 4 分 30 秒再試，這是一行很長的說明文字'),
        width: width,
      );
      expect(tester.takeException(), isNull);
    });
  }

  /// How many dots the box shows.
  int dots(WidgetTester tester) => find
      .byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
            (w.constraints?.maxWidth ?? 99) <= 11,
      )
      .evaluate()
      .length;

  testWidgets('the box says what to type until something is, then shows a '
      'dot for each letter, closer together as they fill it', (tester) async {
    password.clear();
    await show(tester, view());
    expect(find.text('輸入密碼'), findsOneWidget);
    expect(dots(tester), 0);
    password.text = 'abc';
    addTearDown(password.clear);
    await tester.pump();
    expect(find.text('輸入密碼'), findsNothing);
    expect(dots(tester), 3);
    password.text = 'x' * 40;
    await tester.pump();
    expect(dots(tester), 18);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the screen says to type the password, and a tap on '
      'the words brings the keyboard', (tester) async {
    await show(tester, view());
    expect(find.text('輸入密碼'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    field.focusNode!.unfocus();
    await tester.pump();
    expect(field.focusNode!.hasFocus, isFalse);
    await tester.tap(find.byKey(Keys.typePassword));
    await tester.pump();
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets('the arrow in the box opens with what was typed, and with '
      'nothing typed brings the keyboard', (tester) async {
    var opened = 0;
    password.clear();
    await show(
      tester,
      MaterialApp(
        home: UnlockView(
          password: password,
          busy: false,
          onSubmit: () => opened++,
          onRecovery: () {},
        ),
      ),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    field.focusNode!.unfocus();
    await tester.pump();
    await tester.tap(find.byKey(UnlockView.openKey));
    await tester.pump();
    expect(field.focusNode!.hasFocus, isTrue);
    expect(opened, 0);
    password.text = 'abc';
    addTearDown(password.clear);
    await tester.tap(find.byKey(UnlockView.openKey));
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('while the person must wait the arrow opens nothing', (
    tester,
  ) async {
    password.text = 'abc';
    addTearDown(password.clear);
    var opened = 0;
    await show(
      tester,
      MaterialApp(
        home: UnlockView(
          password: password,
          busy: false,
          waiting: '請等 30 秒再試',
          onSubmit: () => opened++,
          onRecovery: () {},
        ),
      ),
    );
    await tester.tap(find.byKey(UnlockView.openKey));
    await tester.pump();
    expect(opened, 0);
  });

  testWidgets('the keyboard put away comes back at a tap on the box or on '
      'the arrow', (tester) async {
    password.clear();
    await show(tester, view());
    expect(tester.testTextInput.isVisible, isTrue);
    for (final again in [Keys.typePassword, UnlockView.openKey]) {
      // The phone's back: the keyboard goes, the focus stays.
      tester.testTextInput.hide();
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.tap(find.byKey(again));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.testTextInput.isVisible, isTrue, reason: '$again');
    }
  });

  testWidgets('a screen reader finds the field where the box is, as large '
      'as a finger', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, view());
    final field = tester.getSemantics(find.bySemanticsLabel('帳本密碼'));
    expect(field.rect.width, greaterThan(200));
    expect(field.rect.height, greaterThanOrEqualTo(Space.target));
    final box = tester.getRect(find.byKey(Keys.typePassword));
    expect(box.contains(tester.getCenter(find.byType(TextField))), isTrue);
    handle.dispose();
  });

  group('the caret says the keyboard types into the box', () {
    /// Whether the caret is lit; null while none shows.
    bool? lit(WidgetTester tester) {
      final caret = find.byType(TypingCaret);
      if (caret.evaluate().isEmpty) return null;
      final drawn = tester.widget<Container>(
        find.descendant(of: caret, matching: find.byType(Container)),
      );
      return (drawn.decoration! as BoxDecoration).color!.a > 0;
    }

    setUp(password.clear);
    tearDown(password.clear);

    testWidgets('it blinks before the words, then after the last dot', (
      tester,
    ) async {
      await show(tester, view());
      final caret = find.byType(TypingCaret);
      final words = tester.getRect(find.text('輸入密碼'));
      expect(tester.getRect(caret).right, lessThanOrEqualTo(words.left));
      expect(words.left - tester.getRect(caret).left, lessThan(10));
      final first = lit(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(lit(tester), isNot(first));
      await tester.pump(const Duration(milliseconds: 500));
      expect(lit(tester), first);

      final before = tester.getRect(caret).left;
      password.text = 'abc';
      await tester.pump();
      expect(lit(tester), isTrue, reason: 'lit as each letter comes');
      expect(tester.getRect(caret).left, closeTo(before + 60, 1));
      password.text = 'x' * 40;
      await tester.pump();
      final box = tester.getRect(find.byKey(UnlockView.openKey));
      expect(tester.getRect(caret).right, lessThanOrEqualTo(box.left));
    });

    testWidgets('a tap on the box lights it, the keyboard already up', (
      tester,
    ) async {
      await show(tester, view());
      while (lit(tester)!) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.byKey(Keys.typePassword));
      await tester.pump();
      expect(lit(tester), isTrue);
      await tester.pump(const Duration(milliseconds: 400));
      expect(lit(tester), isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(lit(tester), isFalse);
    });

    testWidgets('none shows while the box takes nothing, and the words stay '
        'where they were', (tester) async {
      await show(tester, view());
      final words = tester.getRect(find.text('輸入密碼'));
      tester.widget<TextField>(find.byType(TextField)).focusNode!.unfocus();
      await tester.pump();
      expect(lit(tester), isNull);
      expect(tester.getRect(find.text('輸入密碼')), words);
      await tester.tap(find.byKey(Keys.typePassword));
      await tester.pump();
      expect(lit(tester), isTrue);
      await tester.pumpWidget(view(waiting: '請等 30 秒再試'));
      await tester.pump();
      expect(lit(tester), isNull);
    });

    testWidgets('it stands still while the phone asks for less motion', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await show(tester, view());
      for (var i = 0; i < 4; i++) {
        expect(lit(tester), isTrue);
        await tester.pump(const Duration(milliseconds: 500));
      }
    });
  });
}
