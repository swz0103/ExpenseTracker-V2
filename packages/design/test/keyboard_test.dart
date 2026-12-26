import 'package:design/components.dart';
import 'package:design/feedback.dart';
import 'package:design/keyboard.dart';
import 'package:design/popover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late BuildContext page;

  Future<void> show(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) {
            page = context;
            return Column(
              children: [
                const TextField(),
                TextButton(onPressed: () {}, child: const Text('go')),
              ],
            );
          },
        ),
      ),
    ),
  );

  final opened = <String, void Function(BuildContext)>{
    'sheet': (context) => showSheet<void>(context, (_) => const Text('over')),
    'panel': (context) =>
        showPanel<void>(context, (_) => const Dialog(child: Text('over'))),
    'popover': (context) =>
        showPopover<void>(context, above: 0, build: (_) => const Text('over')),
  };
  for (final MapEntry(key: name, value: open) in opened.entries) {
    testWidgets('the keyboard does not come back once a $name over the page '
        'closes', (tester) async {
      await show(tester);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);

      open(page);
      await tester.pumpAndSettle();
      expect(find.text('over'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);

      Navigator.of(page, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      expect(find.text('over'), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
    });
  }

  testWidgets('focus on a button stays: whoever goes by keys keeps the '
      'place', (tester) async {
    await show(tester);
    final node = Focus.of(tester.element(find.text('go')))..requestFocus();
    await tester.pump();
    letKeyboardGo();
    await tester.pump();
    expect(node.hasPrimaryFocus, isTrue);
  });
}
