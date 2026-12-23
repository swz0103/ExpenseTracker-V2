import 'package:flutter/foundation.dart';
import 'package:ledger_captures/ledger_captures.dart' show NoticeAccess;

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';

/// What the phone answers about its notices.
abstract interface class NoticePort {
  /// Whether the app may read them.
  Future<bool> allowed();

  /// Opens the phone's settings where that is turned on or off.
  Future<void> openSettings();
}

/// Whether the phone lets the app read its notices, as last asked
/// ([refresh]): once the ledger is open, and each time the app is back,
/// which it is after the phone's settings were changed.
final class NoticeFeed extends ChangeNotifier implements NoticeAccess {
  NoticeFeed(this._port);

  final NoticePort _port;
  bool? _on;
  var _disposed = false;

  /// Offered once the phone has answered.
  @override
  bool get offered => _on != null;

  @override
  bool get on => _on ?? false;

  Future<void> refresh() async {
    try {
      final on = await _port.allowed();
      if (_disposed || on == _on) return;
      _on = on;
      notifyListeners();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.notices, error, stack);
    }
  }

  @override
  Future<void> openSettings() => _port.openSettings();

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
