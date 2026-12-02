import '../models/broker_settings.dart';

/// What the screens may ask of the book's own settings (D146).
abstract interface class BookSettingsReader {
  /// The broker's terms a trade's fee is suggested at; the standard ones
  /// until set.
  BrokerSettings get broker;

  /// Whether the book keeps broker terms of its own, set here or brought
  /// over once from the phone's old preference.
  bool get brokerKept;
}

/// The settings kept in the book rather than on the phone, so a backup
/// carries them. Plain state; the ledger decides when a change is kept.
final class BookSettingsRepository implements BookSettingsReader {
  BookSettingsRepository({this._broker});

  BrokerSettings? _broker;

  @override
  BrokerSettings get broker => _broker ?? BrokerSettings.standard;

  @override
  bool get brokerKept => _broker != null;

  /// Sets the broker's terms; whether that changed what is kept.
  bool setBroker(BrokerSettings broker) {
    if (_broker == broker) return false;
    _broker = broker;
    return true;
  }

  /// Takes the settings of [other], as when the book is read again.
  void replaceWith(BookSettingsRepository other) => _broker = other._broker;
}
