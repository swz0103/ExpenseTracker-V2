import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/platform/away_clock.dart';
import 'package:expense_tracker/src/core/platform/lock_gate.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

const _password = 'correct horse battery';

/// A new recovery code is never lost to a lock before the person has seen
/// it, and a reset of the keys the ledger locked during is neither cut
/// short nor silent (review 135 MED-1, LOW-1).
void main() {
  late Directory directory;
  late List<_Timer> timers;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('unseen-recovery-');
    timers = [];
  });
  tearDown(() => directory.deleteSync(recursive: true));

  LedgerVault vault() => LedgerVault(
    directory,
    codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
  );

  Startup startup() => Startup(vault());

  LockGate<AppRoute> gate(Startup s) => LockGate<AppRoute>(
    s,
    autoLock: () => AutoLock.immediately,
    clock: AwayClock(running: () => Duration.zero),
    onErrand: () => false,
    timer: (after, then) => _Timer(then)..addTo(timers),
  );

  /// Every byte kept beside the ledger, to look for a code in plain form.
  String everything() => [
    for (final f in directory.listSync(recursive: true))
      if (f is File) latin1.decode(f.readAsBytesSync()),
  ].join('\n');

  test('R135-a: keys reset while away at 立即, then the timer locks: the '
      'next unlock shows the new code, as a reset', () async {
    final s = startup();
    final first = await s.setUp(_password);
    expect(s.takeRecoveryCode(), isNotNull);
    await s.recoverySeen(first);
    final g = gate(s);
    var sessionLocks = 0;
    g.attach(() async => sessionLocks++);
    final resetting = s.resetKeys(password: _password);
    g.left();
    await resetting;
    // The new opening is not drawn while away: nothing took the code.
    for (final t in [...timers]) {
      t.ring();
    }
    await pumpEventQueue();
    expect(s.state, isA<Locked>());
    expect(s.takeRecoveryCode(), isNull, reason: 'not held while locked');

    await s.unlockWithPassword(_password);
    final code = s.takeRecoveryCode();
    expect(code, isNotNull);
    expect(s.takeKeysReset(), isTrue);
    expect(s.keysResetAt, isNotNull);
    expect(everything(), isNot(contains(code!.replaceAll('-', ''))));
    expect(everything(), isNot(contains(code)));
    s.lock();
    // It is the ledger's code.
    final byCode = startup();
    await byCode.unlockWithRecovery(code);
    byCode.lock();
    g.dispose();
  });

  test('a code is shown again after each unlock until it is seen', () async {
    final s = startup();
    final made = await s.setUp(_password);
    expect(s.takeRecoveryCode(), made);
    s.lock();
    await s.unlockWithPassword(_password);
    expect(s.takeRecoveryCode(), made);
    expect(s.takeKeysReset(), isFalse);
    await s.recoverySeen(made);
    s.lock();
    await s.unlockWithPassword(_password);
    expect(s.takeRecoveryCode(), isNull);
    s.lock();
    // A new run of the app too.
    final again = startup();
    await again.unlockWithPassword(_password);
    expect(again.takeRecoveryCode(), isNull);
    again.lock();
  });

  test('a code kept across a new run of the app comes back once the keys '
      'open it', () async {
    final s = startup();
    await s.setUp(_password);
    await s.resetKeys(password: _password);
    final code = s.takeRecoveryCode();
    s.lock();
    final again = startup();
    await again.unlockWithPassword(_password);
    expect(again.takeRecoveryCode(), code);
    expect(again.takeKeysReset(), isTrue);
    again.lock();
  });

  test('a sealed code the keys do not open, or that no longer opens them, '
      'is let go', () async {
    final s = startup();
    final first = await s.setUp(_password);
    await s.recoverySeen(first);
    final open = (s.state as Ready).vault;
    final file = File('${directory.path}/recovery-unseen');
    // Sealed under other keys: a reset that never finished.
    final other = await open.keys.reset(password: _password);
    final box = await FileBox.derive(other.unlocked, FileBox.recovery);
    file.writeAsBytesSync(
      await box.seal(
        'recovery-unseen',
        utf8.encode(jsonEncode({'code': other.recoveryCode})),
      ),
    );
    s.lock();
    await s.unlockWithPassword(_password);
    expect(s.takeRecoveryCode(), isNull);
    expect(file.existsSync(), isFalse);
    // Sealed under these keys, but a code that does not open them.
    final mine = await FileBox.derive(
      (s.state as Ready).vault.keys,
      FileBox.recovery,
    );
    file.writeAsBytesSync(
      await mine.seal(
        'recovery-unseen',
        utf8.encode(jsonEncode({'code': other.recoveryCode})),
      ),
    );
    s.lock();
    await s.unlockWithPassword(_password);
    expect(s.takeRecoveryCode(), isNull);
    expect(file.existsSync(), isFalse);
    s.lock();
  });

  group('a lock while the keys are reset (review 135 LOW-1)', () {
    test('waits for it at every step: the reset is done, the ledger '
        'locks on the new keys and the next unlock shows the code', () async {
      for (var n = 0; ; n++) {
        directory.deleteSync(recursive: true);
        directory.createSync();
        final s = startup();
        final first = await s.setUp(_password);
        await s.recoverySeen(first);
        (s.state as Ready).vault.store.write(
          (w) => w.put('entry', 'e1', '{"amount":1}'),
        );
        var done = false;
        final resetting = s.resetKeys(password: _password)
          ..whenComplete(() => done = true).ignore();
        for (var i = 0; i < n; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        if (done) {
          await resetting;
          s.lock();
          break;
        }
        s.lock();
        await resetting;
        expect(s.state, isA<Locked>(), reason: 'n=$n');
        expect(s.takeResetUndone(), isFalse, reason: 'n=$n');
        await s.unlockWithPassword(_password);
        final code = s.takeRecoveryCode();
        expect(code, allOf(isNotNull, isNot(first)), reason: 'n=$n');
        expect(s.takeKeysReset(), isTrue, reason: 'n=$n');
        expect((s.state as Ready).vault.store.count, 1, reason: 'n=$n');
        s.lock();
        await expectLater(
          startup().unlockWithRecovery(first),
          throwsA(const KeyringException(KeyringError.wrongSecret)),
          reason: 'n=$n: the keys were replaced',
        );
      }
    });

    test('one that fails meanwhile is said at the next unlock', () async {
      final s = startup();
      final first = await s.setUp(_password);
      await s.recoverySeen(first);
      final resetting = s.resetKeys(password: 'not it');
      s.lock();
      expect(s.state, isA<Ready>(), reason: 'the lock waits');
      await expectLater(
        resetting,
        throwsA(const KeyringException(KeyringError.wrongSecret)),
      );
      expect(s.state, isA<Locked>());
      await s.unlockWithPassword(_password);
      expect(s.takeResetUndone(), isTrue);
      expect(s.takeResetUndone(), isFalse, reason: 'said once');
      expect(s.takeRecoveryCode(), isNull);
      s.lock();
    });

    test('one asked for after the ledger locked changes nothing and is '
        'said at the next unlock', () async {
      final s = startup();
      final first = await s.setUp(_password);
      await s.recoverySeen(first);
      s.lock();
      await expectLater(
        s.resetKeys(password: _password),
        throwsA(isA<StateError>()),
      );
      await s.unlockWithPassword(_password);
      expect(s.takeResetUndone(), isTrue);
      s.lock();
    });

    test('one that fails with no lock asked for is said by the screen that '
        'asked, not again', () async {
      final s = startup();
      await s.setUp(_password);
      await expectLater(
        s.resetKeys(password: 'not it'),
        throwsA(const KeyringException(KeyringError.wrongSecret)),
      );
      s.lock();
      await s.unlockWithPassword(_password);
      expect(s.takeResetUndone(), isFalse);
      s.lock();
    });
  });
}

final class _Timer implements Timer {
  _Timer(this._then);

  final void Function() _then;
  var _cancelled = false;

  void addTo(List<_Timer> timers) => timers.add(this);

  void ring() {
    if (!_cancelled) _then();
  }

  @override
  void cancel() => _cancelled = true;

  @override
  bool get isActive => !_cancelled;

  @override
  int get tick => 0;
}
