import 'dart:async';
import 'dart:io';

import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/platform/update_status.dart';
import 'package:expense_tracker/src/features/settings/model/update_settings.dart';
import 'package:expense_tracker/src/features/settings/model/app_update.dart';
import 'package:expense_tracker/src/features/settings/ui/update_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _sha = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

final class _Port implements UpdatePort {
  var outcome = UpdateInstall.started;
  var installs = 0;

  /// Holds the download after its first piece until completed.
  Completer<void>? hold;

  /// Completed once a held download's first piece has arrived.
  final arrived = Completer<void>();

  @override
  Future<String> fetch(Uri url) async =>
      '{"build":200,"version":"0.9.6","sha256":"$_sha","size":3,'
      '"notes":["雲端硬碟可以只備份帳本","打開就檢查更新"]}';

  @override
  Future<void> download(
    Uri url,
    File into,
    void Function(int received) progress, {
    required DownloadCancel cancel,
  }) async {
    into.writeAsStringSync('abc');
    if (hold case final held?) {
      progress(1);
      if (!arrived.isCompleted) arrived.complete();
      // Stopping closes the connection, which ends the wait.
      await Future.any([held.future, cancel.whenAsked]);
      if (cancel.asked) throw const SocketException('Connection closed');
    }
    progress(3);
  }

  /// Completed by the next install asked for, once [nextInstall] waits.
  Completer<void>? _installed;

  /// Done when the panel next asks to install: what the test waits on in
  /// place of a fixed time, which a busy host can outrun.
  Future<void> nextInstall() => (_installed = Completer<void>()).future;

  @override
  Future<UpdateInstall> install(File apk, String sha256) async {
    installs++;
    _installed?.complete();
    _installed = null;
    return outcome;
  }

  /// Completed with how the install handed to Android ended.
  final ended = Completer<InstallEnd?>();

  @override
  Future<InstallEnd?> installEnd() => ended.future;

  /// What comes once it is installed.
  var after = AfterInstall.closes;

  @override
  Future<AfterInstall> afterInstall({required bool? opens}) async => after;

  @override
  Future<OverlayAccess> overlayAccess() async => OverlayAccess.missing;

  @override
  Future<bool> askOverlayAccess() async => false;
}

/// The version is downloaded: whether to have it was answered, so 安裝 and
/// 晚一點再說 are there, and not 更新 nor 略過這一版.
void onlyInstallLeft() {
  expect(find.text('安裝'), findsOneWidget);
  expect(find.byKey(Keys.later), findsOneWidget);
  expect(find.text('更新'), findsNothing);
  expect(find.byKey(Keys.skip), findsNothing);
}

void main() {
  testWidgets('a newer version shows what it changes; 更新 installs it and '
      'stays for how it ends; only its own choices close it', (tester) async {
    final cache = Directory.systemTemp.createTempSync('update-panel-');
    addTearDown(() => cache.deleteSync(recursive: true));
    final port = _Port();
    final preferences = UpdateSettings();
    final update = AppUpdate(port, preferences, cache: cache, build: 190);
    await tester.runAsync(update.check);
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            page = context;
            return const SizedBox();
          },
        ),
      ),
    );

    showUpdatePanel(page, update).ignore();
    await tester.pumpAndSettle();
    expect(find.text('新版 0.9.6'), findsOneWidget);
    expect(find.text('雲端硬碟可以只備份帳本'), findsOneWidget);
    expect(find.textContaining('MB'), findsNothing);
    expect(find.text('更新'), findsOneWidget);
    expect(find.text('安裝'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('新版 0.9.6'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('新版 0.9.6'), findsOneWidget);
    await tester.tap(find.byKey(Keys.later));
    await tester.pumpAndSettle();
    expect(find.text('新版 0.9.6'), findsNothing);
    expect(port.installs, 0);
    expect(update.mayOffer(update.newer!), isFalse);
    expect(preferences.updateLaterUntil, isNotNull);

    showUpdatePanel(page, update).ignore();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.skip));
    await tester.pumpAndSettle();
    expect(find.text('新版 0.9.6'), findsNothing);
    expect(preferences.updateSkipped, 200);

    port.outcome = UpdateInstall.needsPermission;
    showUpdatePanel(page, update).ignore();
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final installing = port.nextInstall();
      await tester.tap(find.byKey(Keys.install));
      await installing;
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('請允許'), findsOneWidget);
    expect(find.textContaining('再按一次安裝'), findsOneWidget);
    onlyInstallLeft();

    port.outcome = UpdateInstall.started;
    await tester.runAsync(() async {
      final installing = port.nextInstall();
      await tester.tap(find.byKey(Keys.install));
      await installing;
    });
    // With Android until the app is ended: that it is under way is said,
    // by a bar that runs on, and nothing can be tapped.
    await tester.pump();
    expect(port.installs, 2);
    expect(find.text('新版 0.9.6'), findsOneWidget);
    expect(find.textContaining('請允許'), findsNothing);
    expect(find.text('安裝中，裝好 App 會自動關閉'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      isNull,
    );
    expect(find.byKey(Keys.install), findsNothing);
    expect(find.byKey(Keys.later), findsNothing);
    // Not installed: why, in the same place.
    await tester.runAsync(() async {
      port.ended.complete(InstallEnd.unverified);
      await pumpEventQueue();
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('還沒向 Google 登記'), findsOneWidget);
    expect(find.textContaining('安裝中'), findsNothing);
    // It can be tried again, or put off.
    onlyInstallLeft();
    await tester.tap(find.byKey(Keys.later));
    await tester.pumpAndSettle();
    expect(find.text('新版 0.9.6'), findsNothing);

    // Opened anew, it does not begin with the failure of before.
    showUpdatePanel(page, update).ignore();
    await tester.pumpAndSettle();
    expect(find.textContaining('還沒向 Google 登記'), findsNothing);
    onlyInstallLeft();
  });

  testWidgets('while it installs, what comes next is what the phone said '
      'will', (tester) async {
    for (final (after, line) in [
      (AfterInstall.opens, '安裝中，裝好會自動打開'),
      (AfterInstall.tells, '安裝中，裝好後點通知打開'),
      (AfterInstall.closes, '安裝中，裝好 App 會自動關閉'),
    ]) {
      final cache = Directory.systemTemp.createTempSync('update-panel-');
      addTearDown(() => cache.deleteSync(recursive: true));
      final port = _Port()
        ..outcome = UpdateInstall.started
        ..after = after;
      final update = AppUpdate(
        port,
        UpdateSettings(),
        cache: cache,
        build: 190,
      );
      await tester.runAsync(update.check);
      late BuildContext page;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(after),
          home: Builder(
            builder: (context) {
              page = context;
              return const SizedBox();
            },
          ),
        ),
      );
      showUpdatePanel(page, update).ignore();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final installing = port.nextInstall();
        await tester.tap(find.byKey(Keys.install));
        await installing;
      });
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(find.textContaining('安裝中'), findsOneWidget);
      // Ends its wait, whose timer outlives the page.
      update.dispose();
    }
  });

  testWidgets('a download under way shows 取消下載, which stops it and '
      'goes back to the choices without a word of failure', (tester) async {
    final cache = Directory.systemTemp.createTempSync('update-panel-');
    addTearDown(() => cache.deleteSync(recursive: true));
    final port = _Port()..hold = Completer<void>();
    final update = AppUpdate(port, UpdateSettings(), cache: cache, build: 190);
    await tester.runAsync(update.check);
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            page = context;
            return const SizedBox();
          },
        ),
      ),
    );
    showUpdatePanel(page, update).ignore();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Keys.install));
    // Until the first piece has arrived, however long the files take:
    // the step itself is waited for, not a time.
    final arriving = Stopwatch()..start();
    while (!port.arrived.isCompleted) {
      if (arriving.elapsed > const Duration(seconds: 30)) {
        fail('waited ${arriving.elapsed} for the first piece');
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pump();
    expect(find.text('下載中 33%'), findsOneWidget);
    await tester.tap(find.byKey(Keys.cancelDownload));
    await tester.pump();
    // Asked: 取消下載 goes at once, while the transfer stops.
    expect(find.byKey(Keys.cancelDownload), findsNothing);
    // Until it has stopped, however long the files take.
    final stopping = Stopwatch()..start();
    while (update.busy) {
      if (stopping.elapsed > const Duration(seconds: 30)) {
        fail('waited ${stopping.elapsed} for the download to stop');
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byKey(Keys.cancelDownload), findsNothing);
    // As before the download: 更新, and its two other choices.
    expect(find.text('更新'), findsOneWidget);
    expect(find.byKey(Keys.skip), findsOneWidget);
    expect(find.textContaining('失敗'), findsNothing);
    expect(port.installs, 0);
    port.hold!.complete();
  });
}
