import 'package:expense_tracker/src/app/about_privacy.dart';
import 'package:expense_tracker/src/core/messages/legal_messages.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

void main() {
  test('every line of the summary is on the page once', () {
    final shown = [for (final (_, items) in PrivacyWords.sections) ...items];
    expect(shown.toSet(), PrivacyItem.values.toSet());
    expect(shown, hasLength(PrivacyItem.values.length));
  });

  testWidgets('each line says the one thing that matters, the rest under it '
      'at a tap; the full policy is linked', (tester) async {
    tester.view.physicalSize = const Size(400, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(const MaterialApp(home: PrivacyPage()));
    expect(find.text(PrivacyWords.gist), findsOneWidget);
    for (final (heading, items) in PrivacyWords.sections) {
      expect(find.text(heading), findsOneWidget);
      for (final item in items) {
        expect(find.text(item.told.first), findsNothing, reason: item.name);
        await tester.tap(find.bySemanticsLabel('${item.title}，${item.gist}'));
        await tester.pumpAndSettle();
        for (final line in item.told) {
          expect(find.text(line), findsOneWidget);
        }
      }
    }
    await go(tester, [PrivacyWords.copyLink]);
    await tester.pump();
    expect(copied, PrivacyWords.policyUrl);
  });
}
