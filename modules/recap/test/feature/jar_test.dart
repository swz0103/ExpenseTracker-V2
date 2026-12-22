import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recap/src/feature/jar.dart';

import '../support/screen.dart';

void main() {
  test('a jar is filled from the bottom up, never past its neck', () {
    final empty = JarPainter.levelAt(0, 148);
    final full = JarPainter.levelAt(1, 148);
    expect(empty, greaterThan(full));
    expect(JarPainter.levelAt(0.5, 148), closeTo((empty + full) / 2, 0.01));
    expect(JarPainter.levelAt(1.4, 148), full);
    expect(JarPainter.levelAt(-1, 148), empty);
  });

  test('drawn again only when what it shows changes', () {
    JarPainter jar({double share = 0.3, double? before, bool dark = false}) =>
        JarPainter(share: share, before: before, dark: dark, contrast: false);
    expect(jar().shouldRepaint(jar()), isFalse);
    expect(jar().shouldRepaint(jar(share: 0.4)), isTrue);
    expect(jar().shouldRepaint(jar(before: 0.4)), isTrue);
    expect(jar().shouldRepaint(jar(dark: true)), isTrue);
  });

  testWidgets('last month is a dashed line across it, when known', (
    tester,
  ) async {
    await onScreen(tester, const Jar(share: 0.3));
    expect(
      find.byType(Jar),
      isNot(
        paints
          ..line()
          ..line()
          ..line(),
      ),
    );
    await onScreen(tester, const Jar(share: 0.3, before: 0.5));
    expect(
      find.byType(Jar),
      paints
        ..line()
        ..line()
        ..line(),
    );
  });
}
