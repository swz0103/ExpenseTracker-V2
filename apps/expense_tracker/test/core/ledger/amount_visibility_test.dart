import 'dart:io';

import 'package:expense_tracker/src/app/bootstrap.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:expense_tracker/src/core/ledger/amount_visibility.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

/// 隱藏金額 is remembered on the phone (SEC-03): it used to start shown at
/// every opening, so the notifications and the home-screen widget written
/// again at the next start carried amounts the person had hidden.
void main() {
  group('the switch', () {
    test('takes the kept choice and hands on each change', () {
      final kept = <bool>[];
      var told = 0;
      final amounts = AmountVisibility()..addListener(() => told++);
      amounts.keepIn(hidden: true, keep: kept.add);
      expect(amounts.hidden, isTrue);
      expect(told, 1);
      expect(kept, isEmpty, reason: 'what was read is not written back');
      amounts.toggle();
      expect(amounts.hidden, isFalse);
      amounts.toggle();
      amounts.reset();
      expect(kept, [false, true, false]);
      expect(told, 4);
    });

    test('the same choice read again tells nothing', () {
      var told = 0;
      final amounts = AmountVisibility()..addListener(() => told++);
      amounts.keepIn(hidden: false, keep: (_) {});
      expect(told, 0);
    });
  });

  testWidgets('the ledger opens with 隱藏金額 as last chosen, and a change '
      'is kept for the next opening', (tester) async {
    final directory = Directory.systemTemp.createTempSync('kept-hidden-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final startup = Startup(
      LedgerVault(
        directory,
        codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
      ),
    );
    final preferences = SavedChoices()..overview.update(amountsHidden: true);
    await tester.runAsync(startup.setUpWithoutPassword);
    startup.takeRecoveryCode();
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      VaultRoot(startup: startup, preferences: preferences),
    );
    for (var i = 0; i < 400 && find.byType(AppShell).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    final Ledger ledger = tester.widget<AppShell>(find.byType(AppShell)).ledger;
    expect(ledger.amounts.hidden, isTrue);
    ledger.amounts.toggle();
    expect(preferences.overview.amountsHidden, isFalse);
    ledger.amounts.toggle();
    expect(preferences.overview.amountsHidden, isTrue);
    // The journal's check after opening slices its work on the test's
    // clock: closed, then given real and test time until none is left.
    startup.lock();
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
  });
}
