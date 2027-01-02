import 'package:expense_tracker/src/core/navigation/back_first.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a page closes before a press of back leaves it.
void main() {
  Widget part(BackSteps? steps, VoidCallback? onBack, {Widget? child}) =>
      BackFirst(steps: steps, onBack: onBack, child: child ?? const SizedBox());

  testWidgets('the press is the innermost open part\'s, and the frame\'s when '
      'nothing is open', (tester) async {
    final steps = BackSteps();
    final closed = <String>[];
    expect(steps.take(), isFalse);
    await tester.pumpWidget(
      part(
        steps,
        () => closed.add('page'),
        child: part(steps, () => closed.add('part')),
      ),
    );
    expect(steps.take(), isTrue);
    expect(closed, ['part']);
    await tester.pumpWidget(
      part(steps, () => closed.add('page'), child: part(steps, null)),
    );
    expect(steps.take(), isTrue);
    expect(closed, ['part', 'page']);
    // Gone from the screen, it hears nothing more.
    await tester.pumpWidget(const SizedBox());
    expect(steps.take(), isFalse);
  });

  testWidgets('a part follows the frame it is given', (tester) async {
    final first = BackSteps();
    final second = BackSteps();
    await tester.pumpWidget(part(first, () {}));
    await tester.pumpWidget(part(second, () {}));
    expect((first.take(), second.take()), (false, true));
    await tester.pumpWidget(part(null, () {}));
    expect(second.take(), isFalse);
  });
}
