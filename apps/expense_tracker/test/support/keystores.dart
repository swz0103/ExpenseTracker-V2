import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

/// A Keystore that refuses to seal, as one that fails on a phone.
final class RefusingKeystore implements DeviceKeyWrapper {
  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) async =>
      throw StateError('keystore');

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) async =>
      throw StateError('keystore');
}

/// The Keystore of this run, counting what it is asked to seal.
final class CountingKeystore implements DeviceKeyWrapper {
  var wraps = 0;

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) {
    wraps++;
    return MemoryKeystore.instance.wrap(secret, context);
  }

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) =>
      MemoryKeystore.instance.unwrap(wrapped, context);
}

/// The Keystore of this run, refusing to open the next [refusals] times,
/// as a busy one at the start.
final class FlakyKeystore implements DeviceKeyWrapper {
  var refusals = 0;

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) =>
      MemoryKeystore.instance.wrap(secret, context);

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) async {
    if (refusals > 0) {
      refusals--;
      throw StateError('keystore busy');
    }
    return MemoryKeystore.instance.unwrap(wrapped, context);
  }
}
