import 'package:flutter/foundation.dart';

import '../models/auto_fix.dart';
import '../models/broker_settings.dart';

/// What the screens may ask of the book's own settings (D146).
abstract interface class BookSettingsReader {
  /// The broker's terms a trade's fee is suggested at; the standard ones
  /// until set.
  BrokerSettings get broker;

  /// Whether the book keeps broker terms of its own, set here or brought
  /// over once from the phone's old preference.
  bool get brokerKept;

  /// What the book step of D153 put right by itself, oldest first.
  List<AutoFix> get autoFixes;

  /// The short names the person gave stocks on 投資 (改簡稱), by code.
  Map<String, String> get stockNames;

  /// Told when the settings change, and when the book is read again
  /// (reloaded or reset): never by an entry or any other record, so what
  /// follows the settings does no work when an entry is saved.
  Listenable get changes;
}

/// The settings kept in the book rather than on the phone, so a backup
/// carries them. Plain state; the ledger decides when a change is kept.
final class BookSettingsRepository implements BookSettingsReader {
  BookSettingsRepository({
    this._broker,
    List<AutoFix> autoFixes = const [],
    Map<String, String> stockNames = const {},
  }) : _autoFixes = List.unmodifiable(autoFixes),
       _stockNames = Map.unmodifiable(stockNames);

  BrokerSettings? _broker;
  List<AutoFix> _autoFixes;
  Map<String, String> _stockNames;

  @override
  List<AutoFix> get autoFixes => _autoFixes;

  @override
  BrokerSettings get broker => _broker ?? BrokerSettings.standard;

  @override
  bool get brokerKept => _broker != null;

  @override
  Map<String, String> get stockNames => _stockNames;

  /// Calls the stock [code] by [name], or by the name it comes with for
  /// null; whether that changed what is kept.
  bool nameStock(String code, String? name) {
    if (_stockNames[code] == name) return false;
    _stockNames = Map.unmodifiable({
      for (final MapEntry(key: other, value: kept) in _stockNames.entries)
        if (other != code) other: kept,
      code: ?name,
    });
    return true;
  }

  /// Sets the broker's terms; whether that changed what is kept.
  bool setBroker(BrokerSettings broker) {
    if (_broker == broker) return false;
    _broker = broker;
    return true;
  }

  /// Marks each of [fixes] seen (D161); those it marked, none when each
  /// was seen already or is not kept.
  /// Each found by its [AutoFix.key], once, however many are kept
  /// (review 117, R117-1).
  List<AutoFix> markSeen(Iterable<AutoFix> fixes) {
    final wanted = {for (final f in fixes) f.key};
    final marked = <AutoFix>[];
    final kept = <AutoFix>[];
    for (final f in _autoFixes) {
      if (!f.seen && wanted.contains(f.key)) {
        marked.add(f);
        kept.add(f.asSeen);
      } else {
        kept.add(f);
      }
    }
    if (marked.isEmpty) return const [];
    _autoFixes = List.unmodifiable(kept);
    return marked;
  }

  /// Takes the settings of [other], as when the book is read again.
  /// The ledger tells [changes] once the whole book is taken.
  void replaceWith(BookSettingsRepository other) {
    _broker = other._broker;
    _autoFixes = other._autoFixes;
    _stockNames = other._stockNames;
  }

  @override
  Listenable get changes => _changes;
  final _changes = _Changes();

  /// Tells those following [changes], once the change is kept.
  void tell() => _changes.tell();
}

final class _Changes extends ChangeNotifier {
  void tell() => notifyListeners();
}
