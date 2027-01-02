import 'package:flutter/foundation.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/messages/update_messages.dart';
import '../../../core/platform/update_status.dart';
import 'app_update.dart';
import 'update_settings.dart';

/// 更新後自動打開: whether the app opens itself once an update is in, as the
/// person chose it and as far as the phone allows it. From Android 10 that
/// takes a permission only the system's own page can give or take back,
/// so what the phone says is read again each time the app is come back to
/// ([read]), and the choice alone never counts as on.
final class UpdateOpening extends ChangeNotifier {
  UpdateOpening(this._port, this._settings);

  final UpdatePort _port;
  final UpdateSettings _settings;

  /// What the phone last said; null until it has, and when it cannot.
  OverlayAccess? _access;

  /// Whether the system's page was opened to turn it on, and the person
  /// has not come back from it yet.
  var _asked = false;

  /// Whether it is on. Where nothing has to be allowed (Android 9 and
  /// earlier) it is until turned off, and elsewhere off until turned on.
  bool get on => switch (_access) {
    OverlayAccess.notNeeded => _settings.updateOpens ?? true,
    OverlayAccess.missing => false,
    OverlayAccess.allowed || null => _settings.updateOpens ?? false,
  };

  /// Whether the phone still allows what is turned off here: only the
  /// system's page can take that back.
  bool get allowedForNothing => !on && _access == OverlayAccess.allowed;

  /// Whether turning it on takes the person to the system's page first.
  bool get asksFirst => _access == OverlayAccess.missing;

  /// Asks the phone how it stands now. True when the person is back from
  /// the page [turn] opened and did not allow it, which leaves it off.
  Future<bool> read() async {
    try {
      _access = await _port.overlayAccess();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(UpdateMessages.openingStep, error, stack);
      _access = null;
    }
    final refused = _asked && _access != OverlayAccess.allowed;
    _asked = false;
    if (refused) _settings.update(updateOpens: false);
    _tell();
    return refused;
  }

  /// Turns it [on], or off at once. Where the phone has yet to allow it,
  /// the system's page opens, and [read] on coming back says what became
  /// of it; false when there is no page to open, which leaves it off.
  Future<bool> turn(bool on) async {
    if (on && _access == null) await read();
    _asked =
        on &&
        switch (_access) {
          OverlayAccess.missing || null => true,
          OverlayAccess.notNeeded || OverlayAccess.allowed => false,
        };
    _settings.update(updateOpens: on);
    _tell();
    if (!_asked || await openPage()) return true;
    _asked = false;
    _settings.update(updateOpens: false);
    _tell();
    return false;
  }

  /// The ledger may have been locked, and this gone with it, while the
  /// phone was asked.
  void _tell() {
    if (!_gone) notifyListeners();
  }

  var _gone = false;

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  /// Opens the system's page; false when this phone has none.
  Future<bool> openPage() async {
    try {
      return await _port.askOverlayAccess();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(UpdateMessages.openingStep, error, stack);
      return false;
    }
  }
}
