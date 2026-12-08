import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/preference_choices.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [LockSettings] to follow.
enum LockTopic {
  /// [LockSettings.autoLock].
  lock,
}

/// What 安全 keeps of the person's choices, in its own file
/// (`StateFolder`): how long away locks a ledger with a password.
final class LockSettings extends SavedState<LockTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  LockSettings() : super(LockTopic.values);

  /// Its keys, as the one settings file of 0.22 had them.
  static const savedAs = StatePart('lock', keys: ['autoLock']);

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _autoLock = AutoLock.values.firstWhere(
      (a) => a.name == json.text('autoLock'),
      orElse: () => AutoLock.standard,
    );
  }

  @override
  Map<String, Object?> get plainFields => {'autoLock': _autoLock.name};

  @override
  List<Object?> of(LockTopic topic) => switch (topic) {
    LockTopic.lock => [_autoLock],
  };

  /// How long away locks a ledger with a password; read by the lock gate
  /// each time the app comes back.
  AutoLock get autoLock => _autoLock;
  var _autoLock = AutoLock.standard;

  void update({AutoLock? autoLock}) =>
      change(() => _autoLock = autoLock ?? _autoLock);
}
