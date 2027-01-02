/// Leaving an edit form with changes asks 要捨棄修改嗎？ first,
/// however it is left; an unchanged form, or one saved, leaves at once.
library;

import 'package:design/design_system.dart';
import 'package:design/dialogs.dart';
import 'package:design/recovery_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _field = ValueKey('field');
const _save = ValueKey('save');

/// A form with one field; 儲存 closes it with what was typed.
class _Form extends StatefulWidget {
  const _Form();

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  var _text = '';

  @override
  Widget build(BuildContext context) => EditGuard(
    changed: _text.isNotEmpty,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(key: _field, onChanged: (t) => setState(() => _text = t)),
          Row(
            children: [
              const Expanded(child: CancelButton()),
              Expanded(
                child: PanelButton(
                  'save',
                  key: _save,
                  onTap: () => EditGuard.close(context, _text),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

void main() {
  /// Opens the form in a sheet; what it closed with lands in [result].
  Future<List<Object?>> open(WidgetTester tester) async {
    final result = <Object?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result.add(await showSheet<String>(context, (_) => _Form())),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  Future<void> type(WidgetTester tester) async {
    await tester.enterText(find.byKey(_field), 'x');
    await tester.pumpAndSettle();
  }

  bool asked() => find.text('要捨棄修改嗎？').evaluate().isNotEmpty;

  testWidgets('an unchanged form leaves on 取消 without asking', (tester) async {
    final result = await open(tester);
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(asked(), isFalse);
    expect(find.byType(_Form), findsNothing);
    expect(result, [null]);
  });

  testWidgets('取消 with changes asks; 繼續編輯 keeps the form as it was', (
    tester,
  ) async {
    await open(tester);
    await type(tester);
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(asked(), isTrue);
    expect(find.text('繼續編輯'), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    expect(find.byType(_Form), findsOneWidget);
    expect(find.text('x'), findsOneWidget);
    // Asked again the next time: still guarded.
    await tester.tap(find.byKey(Keys.cancelEdit));
    await tester.pumpAndSettle();
    expect(asked(), isTrue);
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(find.byType(_Form), findsNothing);
  });

  testWidgets('back and a tap beside the sheet ask too', (tester) async {
    await open(tester);
    await type(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(asked(), isTrue);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(asked(), isTrue);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    expect(find.byType(_Form), findsOneWidget);
  });

  testWidgets('a swipe down asks, and 繼續編輯 brings the sheet back up', (
    tester,
  ) async {
    await open(tester);
    await type(tester);
    final top = tester.getTopLeft(find.byType(_Form));
    await tester.fling(find.byType(_Form), const Offset(0, 400), 2000);
    await tester.pumpAndSettle();
    expect(asked(), isTrue);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    expect(find.byType(_Form), findsOneWidget);
    expect(tester.getTopLeft(find.byType(_Form)), top);
    expect(find.text('x'), findsOneWidget);
  });

  testWidgets('saving leaves at once, with what was saved', (tester) async {
    final result = await open(tester);
    await type(tester);
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();
    expect(asked(), isFalse);
    expect(result, ['x']);
  });

  group('asked for from outside the app', () {
    /// What [EditGuard.leaveAll] came to; null while it waits.
    bool? left;
    setUp(() => left = null);

    NavigatorState navigator(WidgetTester tester) =>
        tester.state<NavigatorState>(find.byType(Navigator).first);

    Future<void> leave(WidgetTester tester) async {
      EditGuard.leaveAll(navigator(tester)).then((all) => left = all).ignore();
      await tester.pumpAndSettle();
    }

    testWidgets('everything over the first page closes, the top first, with '
        'nothing to ask', (tester) async {
      final result = await open(tester);
      tell(tester.element(find.byType(_Form)), 'a', 'b').ignore();
      await tester.pumpAndSettle();
      await leave(tester);
      expect(left, isTrue);
      expect(asked(), isFalse);
      expect(find.byType(_Form), findsNothing);
      expect(result, [null]);
    });

    testWidgets('a form with changes is asked about before it goes: 捨棄 '
        'goes on, 繼續編輯 stays in it', (tester) async {
      await open(tester);
      await type(tester);
      // A question of its own open over it, left without an answer.
      confirm(tester.element(find.byType(_Form)), 'c', 'd').ignore();
      await tester.pumpAndSettle();
      await leave(tester);
      expect(asked(), isTrue);
      expect(left, isNull);
      await tester.tap(find.byKey(Keys.confirmCancel));
      await tester.pumpAndSettle();
      expect(left, isFalse);
      expect(find.text('x'), findsOneWidget);
      // Still guarded, and asked again the next time.
      left = null;
      await leave(tester);
      await tester.tap(find.byKey(Keys.confirm));
      await tester.pumpAndSettle();
      expect(left, isTrue);
      expect(find.byType(_Form), findsNothing);
      expect(asked(), isFalse);
    });

    testWidgets('asked for again while the question is open, it is asked '
        'once', (tester) async {
      await open(tester);
      await type(tester);
      await leave(tester);
      bool? first;
      EditGuard.leaveAll(navigator(tester)).then((all) => first = all).ignore();
      await tester.pumpAndSettle();
      expect(left, isFalse, reason: 'the newer one goes on');
      expect(find.text('要捨棄修改嗎？'), findsOneWidget);
      await tester.tap(find.byKey(Keys.confirm));
      await tester.pumpAndSettle();
      expect(first, isTrue);
      expect(find.byType(_Form), findsNothing);
    });

    testWidgets('a panel that only its own button closes is waited for', (
      tester,
    ) async {
      await open(tester);
      showRecoveryCode(
        tester.element(find.byType(_Form)),
        'AAAA-BBBB',
      ).ignore();
      await tester.pumpAndSettle();
      await leave(tester);
      expect(left, isNull);
      expect(find.text('新的救援碼'), findsOneWidget);
      await tester.tap(find.text('存好了'));
      await tester.pumpAndSettle();
      expect(left, isTrue);
      expect(find.byType(_Form), findsNothing);
    });

    testWidgets('down to the page asked for and no further', (tester) async {
      await open(tester);
      await type(tester);
      final form = tester.element(find.byType(_Form));
      tell(form, 'a', 'b').ignore();
      await tester.pumpAndSettle();
      EditGuard.leaveAll(
        navigator(tester),
        downTo: ModalRoute.of(form),
      ).then((all) => left = all).ignore();
      await tester.pumpAndSettle();
      expect(left, isTrue);
      expect(asked(), isFalse);
      expect(find.text('a'), findsNothing);
      expect(find.byType(_Form), findsOneWidget);
    });
  });
}
