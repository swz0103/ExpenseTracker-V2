import 'dart:io';

import 'package:design/components/marks.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/platform/update_status.dart';
import 'package:expense_tracker/src/features/settings/model/app_update.dart';
import 'package:expense_tracker/src/features/settings/model/update_opening.dart';
import 'package:expense_tracker/src/features/settings/model/update_settings.dart';
import 'package:expense_tracker/src/features/settings/ui/update_opening_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A phone that says [access] of an app opening itself, and counts how
/// often its page for that was opened.
final class _Phone implements UpdatePort {
  _Phone(this.access);

  /// Null when it cannot be asked.
  OverlayAccess? access;
  var hasPage = true;
  var pages = 0;

  @override
  Future<OverlayAccess> overlayAccess() async =>
      access ?? (throw StateError('no channel'));

  @override
  Future<bool> askOverlayAccess() async {
    pages++;
    return hasPage;
  }

  @override
  Future<String> fetch(Uri url) => throw UnimplementedError();

  @override
  Future<void> download(
    Uri url,
    File into,
    void Function(int received) progress, {
    required DownloadCancel cancel,
  }) => throw UnimplementedError();

  @override
  Future<UpdateInstall> install(File apk, String sha256) =>
      throw UnimplementedError();

  @override
  Future<InstallEnd?> installEnd() => throw UnimplementedError();

  @override
  Future<AfterInstall> afterInstall({required bool? opens}) =>
      throw UnimplementedError();
}

void main() {
  const takeBack = '到系統設定收回權限';
  const refused = '沒有允許，更新後不會自動打開';
  late _Phone phone;
  late UpdateSettings settings;

  setUp(ErrorLog.instance.clear);

  Future<void> open(WidgetTester tester) async {
    final opening = UpdateOpening(phone, settings);
    addTearDown(opening.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ListView(children: [UpdateOpeningCard(opening)])),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Leaves the app for the system's page and comes back.
  Future<void> leaveAndComeBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  /// As the card shows it.
  bool on(WidgetTester tester) =>
      tester.widget<TickSwitch>(find.byType(TickSwitch)).value;

  Future<void> tapCard(WidgetTester tester) async {
    await tester.tap(find.byType(TickSwitch));
    await tester.pumpAndSettle();
  }

  testWidgets('off at first; turned on, it leads to the phone\'s page and is '
      'on once back with it allowed', (tester) async {
    phone = _Phone(OverlayAccess.missing);
    settings = UpdateSettings();
    await open(tester);
    expect(on(tester), isFalse);
    expect(phone.pages, 0);
    await tapCard(tester);
    expect(phone.pages, 1);
    expect(find.textContaining('顯示在其他應用程式上層'), findsOneWidget);
    // Not on before the phone says so.
    expect(on(tester), isFalse);
    phone.access = OverlayAccess.allowed;
    await leaveAndComeBack(tester);
    expect(on(tester), isTrue);
    expect(settings.updateOpens, isTrue);
    expect(find.text(refused), findsNothing);
    expect(find.text(takeBack), findsNothing);
  });

  testWidgets('back without allowing it, it stays off and says so, once', (
    tester,
  ) async {
    phone = _Phone(OverlayAccess.missing);
    settings = UpdateSettings();
    await open(tester);
    await tapCard(tester);
    await leaveAndComeBack(tester);
    expect(on(tester), isFalse);
    expect(settings.updateOpens, isFalse);
    expect(find.text(refused), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    await leaveAndComeBack(tester);
    expect(find.text(refused), findsNothing);
    // Allowed there later, for no one asked here: still off.
    phone.access = OverlayAccess.allowed;
    await leaveAndComeBack(tester);
    expect(on(tester), isFalse);
  });

  testWidgets('turned off it is off at once, and the way to take the '
      'permission back is there until it is', (tester) async {
    phone = _Phone(OverlayAccess.allowed);
    settings = UpdateSettings()..update(updateOpens: true);
    await open(tester);
    expect(on(tester), isTrue);
    expect(find.text(takeBack), findsNothing);
    await tapCard(tester);
    expect(on(tester), isFalse);
    expect(settings.updateOpens, isFalse);
    expect(phone.pages, 0);
    expect(find.text(takeBack), findsOneWidget);
    await tester.tap(find.byKey(Keys.openingTakeBack));
    await tester.pumpAndSettle();
    expect(phone.pages, 1);
    phone.access = OverlayAccess.missing;
    await leaveAndComeBack(tester);
    expect(find.text(takeBack), findsNothing);
    // Taken back as asked: nothing was refused.
    expect(find.text(refused), findsNothing);
  });

  testWidgets('with the permission still given, it is turned on again '
      'without the page', (tester) async {
    phone = _Phone(OverlayAccess.allowed);
    settings = UpdateSettings()..update(updateOpens: false);
    await open(tester);
    expect(on(tester), isFalse);
    await tapCard(tester);
    expect(on(tester), isTrue);
    expect(phone.pages, 0);
  });

  testWidgets('the permission taken away later shows it off, and given '
      'again on', (tester) async {
    phone = _Phone(OverlayAccess.allowed);
    settings = UpdateSettings()..update(updateOpens: true);
    await open(tester);
    expect(on(tester), isTrue);
    phone.access = OverlayAccess.missing;
    await leaveAndComeBack(tester);
    expect(on(tester), isFalse);
    expect(find.text(refused), findsNothing);
    phone.access = OverlayAccess.allowed;
    await leaveAndComeBack(tester);
    expect(on(tester), isTrue);
  });

  testWidgets('Android 9 and earlier need nothing allowed: on until turned '
      'off, and no page is opened', (tester) async {
    phone = _Phone(OverlayAccess.notNeeded);
    settings = UpdateSettings();
    await open(tester);
    expect(on(tester), isTrue);
    await tapCard(tester);
    expect(on(tester), isFalse);
    expect(find.text(takeBack), findsNothing);
    await tapCard(tester);
    expect(on(tester), isTrue);
    expect(phone.pages, 0);
  });

  testWidgets('a phone with no such page leaves it off and says so', (
    tester,
  ) async {
    phone = _Phone(OverlayAccess.missing)..hasPage = false;
    settings = UpdateSettings();
    await open(tester);
    await tapCard(tester);
    expect(phone.pages, 1);
    expect(find.text('這支手機沒有這項設定，更新後不會自動打開'), findsOneWidget);
    expect(on(tester), isFalse);
    expect(settings.updateOpens, isFalse);
  });

  testWidgets('a phone that cannot say shows the choice and notes why', (
    tester,
  ) async {
    phone = _Phone(null);
    settings = UpdateSettings();
    await open(tester);
    expect(on(tester), isFalse);
    expect(ErrorLog.instance.entries.single.$2, contains('更新後自動打開'));
  });
}
