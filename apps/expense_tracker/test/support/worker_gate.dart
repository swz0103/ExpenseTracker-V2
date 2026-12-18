import 'dart:async';
import 'dart:isolate';

/// Work for a store's worker ([work], handed to `workApart`) that holds
/// the store until the test lets it go ([release]): what the test checks
/// meanwhile does not race a wait on the clock.
final class WorkerGate {
  WorkerGate() {
    _ready = _replies.first.then((port) => _worker = port as SendPort);
  }

  final _replies = ReceivePort();
  late final Future<void> _ready;
  SendPort? _worker;

  /// The work the worker runs: it waits there until [release].
  Future<void> Function(Object?) get work => _heldUntilTold(_replies.sendPort);

  /// Lets the worker's [work] end.
  Future<void> release() async {
    await _ready;
    _worker!.send(null);
  }
}

/// Kept apart from [WorkerGate], so the closure sent to the worker carries
/// only the port it answers on.
Future<void> Function(Object?) _heldUntilTold(SendPort back) => (_) async {
  final inbox = ReceivePort();
  back.send(inbox.sendPort);
  await inbox.first;
};
