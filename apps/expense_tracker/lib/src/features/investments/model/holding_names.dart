import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [HoldingNames] to follow.
enum HoldingNamesTopic {
  /// The short names given.
  names,
}

/// The short names the person gave stocks on 投資 (改簡稱), by code, in a
/// file of its own (`StateFolder`), sealed: which stocks they are says who
/// the person is. Kept on this phone and not in the book: an older version
/// could not restore a backup with rows it does not know (ADR-0017), and a
/// name is only how this phone shows a stock.
final class HoldingNames extends SavedState<HoldingNamesTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its files (`StateFolder.keep`).
  HoldingNames() : super(HoldingNamesTopic.values);

  static const savedAs = StatePart(
    'investments',
    keys: [],
    privateKeys: ['holdingNames'],
  );

  Map<String, String> _names = const {};

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {}

  @override
  bool readPrivate(JsonFields json) {
    if (!json.json.containsKey('holdingNames')) return false;
    final names = json.object('holdingNames');
    _names = {
      if (names != null)
        for (final code in names.json.keys)
          if (names.text(code) case final name? when name.isNotEmpty)
            code: name,
    };
    return true;
  }

  @override
  Map<String, Object?> get plainFields => const {};

  @override
  Map<String, Object?> get privateFields => {'holdingNames': _names};

  @override
  bool get noPrivate => _names.isEmpty;

  @override
  List<Object?> of(HoldingNamesTopic topic) => switch (topic) {
    HoldingNamesTopic.names => [
      for (final MapEntry(key: code, value: name) in _names.entries)
        '$code $name',
    ],
  };

  /// What the person calls [code]; null for the name it comes with.
  String? nameOf(String code) => _names[code];

  /// Calls [code] by [name] from now on; null for the name it comes with.
  void keep(String code, String? name) {
    privateChosen = true;
    change(
      () => _names = {
        for (final MapEntry(key: other, value: kept) in _names.entries)
          if (other != code) other: kept,
        code: ?name,
      },
    );
  }
}
