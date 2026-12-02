import 'dart:async';

import '../core/ledger/ledger.dart';
import '../core/platform/preferences.dart';

/// Keeps the book's broker terms and the phone's copy of them in step
/// (D146, FIX-R53), asked on opening and when the book's settings change
/// or it is read again (`BookSettingsReader.changes`), never on a save.
///
/// - A book that keeps no terms takes the phone's: a backup made before
///   D146 restores none, and the phone still has them.
/// - A phone copy an older app changed wins over the book's: an older
///   app keeps only the keys it knows, so the mark that the copy is the
///   book's is gone, and a copy that then differs was changed there,
///   after the book's last copy. The newer change wins; nothing is asked,
///   since the person made it last.
/// - Otherwise the phone copies the book's, so an older app shows them.
///
/// The phone's copy is never cleared, so neither a refused write nor an
/// old backup can lose the terms.
final class PhoneBroker {
  PhoneBroker(this._ledger, this._preferences);

  final Ledger _ledger;
  final Preferences? _preferences;

  /// The phone's terms brought into the book whose write is not yet
  /// known to be kept: not brought again meanwhile, and, if the write was
  /// refused, not until the book is opened again, since another try would
  /// only be refused in turn. Cleared once the write is kept, so a later
  /// reload or reset that leaves the book without terms brings them in
  /// again (review 83 R83-5).
  BrokerSettings? _pending;

  /// Whether the write that brought [_pending] in is still under way: the
  /// phone copies nothing from the book meanwhile, so a refused write
  /// cannot overwrite an older app's change with the terms read back.
  var _waiting = false;

  void keepInStep() {
    final preferences = _preferences;
    if (preferences == null) return;
    final phone = preferences.phoneBroker;
    final book = _ledger.settings;
    bool elsewhere() =>
        book.brokerKept &&
        !preferences.brokerFromBook &&
        phone != null &&
        phone != book.broker;
    if (phone != null && phone != _pending) {
      final (pending, waiting) = (_pending, _waiting);
      // Set first: bringing them in tells the settings changed, and so
      // asks this again.
      _pending = phone;
      _waiting = true;
      if (_ledger.settingsCommands.adoptFromPhone(
        phone,
        changedElsewhere: elsewhere(),
      )) {
        unawaited(_settled(phone));
      } else {
        _pending = pending;
        _waiting = waiting;
      }
    }
    // An older app's change the book has not taken stays on the phone, so
    // a refused write does not lose it.
    if (book.brokerKept && !_waiting && !elsewhere()) {
      preferences.keepBrokerFromBook(book.broker);
    }
  }

  /// Once the write bringing [brought] in is kept, or refused.
  Future<void> _settled(BrokerSettings brought) async {
    final kept = await _ledger.keptAll();
    if (_pending != brought) return;
    _waiting = false;
    if (kept) {
      _pending = null;
      // The person changed the terms while the write was under way: the
      // newer change, so the phone takes it rather than bringing the old
      // terms back over it (review 85 #5).
      final book = _ledger.settings;
      if (book.brokerKept && book.broker != brought) {
        _preferences?.keepBrokerFromBook(book.broker);
      }
    }
    keepInStep();
  }
}
