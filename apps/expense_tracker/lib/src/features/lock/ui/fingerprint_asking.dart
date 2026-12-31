import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/platform/startup_state.dart';

/// When the lock screen asks for the fingerprint without a tap: once as it
/// opens, after the opening animation when that plays, and once each time
/// the app is back to it. Never while the app is
/// off the screen, where a ledger locks too: the phone shows no prompt
/// there.
final class FingerprintAsking with WidgetsBindingObserver {
  FingerprintAsking({
    required this._state,
    required this._free,
    required this._ask,
  });

  final StartupState Function() _state;

  /// Whether the password form shows, or is next, the opening played: not
  /// busy and with nothing typed.
  final bool Function() _free;

  final Future<void> Function() _ask;

  late bool _away;

  /// To be asked for as soon as it can be.
  var _due = true;

  /// The prompt is up; [_cut] when the app was left meanwhile, which takes
  /// it away.
  var _asking = false;
  var _cut = false;

  static bool _offScreen(AppLifecycleState? state) => switch (state) {
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => true,
    _ => false,
  };

  /// The lock screen opens: asks after its first frame.
  void open() {
    final binding = WidgetsBinding.instance..addObserver(this);
    _away = _offScreen(binding.lifecycleState);
    binding.addPostFrameCallback((_) => askIfDue());
  }

  void close() {
    _due = false;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_offScreen(state)) {
      if (_away) return;
      _away = true;
      // A prompt still up says itself how it ended.
      _asking ? _cut = true : _due = true;
    } else if (state == AppLifecycleState.resumed) {
      _away = false;
      askIfDue();
    }
  }

  /// This phone can open the ledger with a fingerprint or face.
  bool get offered => switch (_state()) {
    Locked(:final deviceUnlock) => deviceUnlock,
    _ => false,
  };

  /// Asks when it is to be asked for now; whether it did.
  bool askIfDue() {
    if (!_due || _away || !_free()) return false;
    if (_state() case Locked(deviceUnlock: true, askFirst: true)) {
      unawaited(_ask());
      return true;
    }
    return false;
  }

  /// The prompt is up until [asked] is answered, by a tap or not.
  Future<DeviceAnswer> during(Future<DeviceAnswer> asked) {
    _due = false;
    _cut = false;
    _asking = true;
    return asked.whenComplete(() => _asking = false);
  }

  /// The prompt ended with [answer]; whether it is due again. One the app
  /// was left from is asked for again once it is back; one the phone took
  /// away with the app on the screen waits for a tap.
  bool ended(DeviceAnswer answer) =>
      _due = _cut && answer == DeviceAnswer.interrupted;
}
