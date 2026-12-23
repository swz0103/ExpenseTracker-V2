import 'package:expense_tracker/src/app/android/google_adapter.dart';
import 'package:expense_tracker/src/app/android/mail_adapter.dart';
import 'package:expense_tracker/src/app/android/platform_channel.dart';
import 'package:expense_tracker/src/core/platform/errands.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("only asking with Google's screens is a trip out of the app", (
    tester,
  ) async {
    final away = <bool>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      away.add(Errands.any);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    expect(await androidGoogleToken('driveToken', interactive: false), isNull);
    expect(await androidGoogleToken('driveToken', interactive: true), isNull);
    expect(away, [false, true]);
  });

  testWidgets('access is asked of the phone for mail alone, and forgotten '
      'through it', (tester) async {
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(platformChannel, (call) async {
      calls.add(call);
      return call.method == 'mailToken' ? 'token' : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(platformChannel, null),
    );
    final box = androidMailBox();
    expect(await box.signIn(), isTrue);
    await box.signOut(keepLeave: true);
    expect(await box.signIn(interactive: false), isTrue);
    expect(
      [for (final c in calls) '${c.method} ${c.arguments}'],
      [
        'mailToken {interactive: true}',
        'clearGoogleToken {token: token}',
        'mailToken {interactive: false}',
      ],
    );
  });
}
