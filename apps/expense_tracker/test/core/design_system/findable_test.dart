import 'package:expense_tracker/src/core/design_system/findable.dart';
import 'package:expense_tracker/src/core/formatting/setting_topic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A page opened on a setting a search found says so when the setting's
/// card never shows, as the phone's notification strip does not until
/// the phone reports (FIX-R43); it waits [findGrace] for a card that
/// comes late.
void main() {
  const sought = SettingTopic('手機的通知設定');

  Future<List<String>> open(
    WidgetTester tester, {
    required ValueNotifier<bool> shown,
  }) async {
    final missing = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FindScope(
            sought: sought,
            onMissing: () => missing.add('missing'),
            child: ValueListenableBuilder(
              valueListenable: shown,
              builder: (context, on, _) => ListView(
                children: [
                  const Text('其他'),
                  if (on) const Findable(topic: sought, child: Text('通知設定')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return missing;
  }

  testWidgets('a card that never shows is told once, after the wait', (
    tester,
  ) async {
    final missing = await open(tester, shown: ValueNotifier(false));
    await tester.pump(findGrace - const Duration(milliseconds: 1));
    expect(missing, isEmpty, reason: 'not before the wait');
    await tester.pump(const Duration(milliseconds: 1));
    expect(missing, ['missing']);
    await tester.pump(findGrace * 2);
    expect(missing, hasLength(1));
  });

  testWidgets('a card that comes within the wait says nothing', (tester) async {
    final shown = ValueNotifier(false);
    final missing = await open(tester, shown: shown);
    await tester.pump(findGrace ~/ 2);
    // The phone answered: the card shows, framed.
    shown.value = true;
    await tester.pump();
    await tester.pump();
    await tester.pump(findGrace);
    expect(missing, isEmpty);
    await tester.pumpAndSettle();
  });
}
