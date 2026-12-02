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

  /// The phone's terms last brought into the book: the same are brought
  /// in once per opening, since a book that keeps none again just after
  /// refused them, and another try would only be refused in turn.
  BrokerSettings? _brought;

  void keepInStep() {
    final preferences = _preferences;
    if (preferences == null) return;
    final phone = preferences.phoneBroker;
    final book = _ledger.settings;
    if (phone != _brought &&
        _ledger.settingsCommands.adoptFromPhone(
          phone,
          changedElsewhere:
              book.brokerKept &&
              !preferences.brokerFromBook &&
              phone != book.broker,
        )) {
      _brought = phone;
    }
    if (book.brokerKept) preferences.keepBrokerFromBook(book.broker);
  }
}
