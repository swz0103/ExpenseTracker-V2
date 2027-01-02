import 'package:core/money/typed_text.dart' show searchKey;

/// The stocks by their names, as the exchanges list them: a broker's
/// statement may say the name alone, and a person knows it before the
/// code.
final class StockNames {
  StockNames(this.names);

  /// None known, as with no network.
  static final none = StockNames(const {});

  /// Each code's name.
  final Map<String, String> names;

  late final Map<String, List<String>> _codes = () {
    final codes = <String, List<String>>{};
    names.forEach((code, name) => (codes[_plain(name)] ??= []).add(code));
    return codes;
  }();

  /// The code of the one stock whose very name is [name]; null for none, or
  /// for more than one.
  String? codeNamed(String name) => switch (_codes[_plain(name)]) {
    [final code] => code,
    _ => null,
  };

  /// The code of the stock called [name]: the one whose name it is, or the
  /// only one whose name begins with it or that it begins with, as a name
  /// cut to fit its column; null for none, or for more than one.
  String? codeOf(String name) {
    final plain = _plain(name);
    if (_codes[plain] case final codes?) {
      return codes.length == 1 ? codes.single : null;
    }
    if (plain.length < _shortestCut) return null;
    String? found;
    for (final MapEntry(key: other, value: codes) in _codes.entries) {
      if (other.length < _shortestCut ||
          !other.startsWith(plain) && !plain.startsWith(other)) {
        continue;
      }
      if (found != null || codes.length > 1) return null;
      found = codes.single;
    }
    return found;
  }

  /// A name this short is too little to tell a cut one by.
  static const _shortestCut = 4;

  /// The stocks [typed] may mean, the code or the name beginning with it
  /// first, at most [most].
  List<(String code, String name)> like(String typed, {int most = 5}) {
    final plain = _plain(typed);
    if (plain.isEmpty) return const [];
    final begins = <(String, String)>[];
    final holds = <(String, String)>[];
    names.forEach((code, name) {
      final other = _plain(name);
      if (code.toLowerCase().startsWith(plain) || other.startsWith(plain)) {
        begins.add((code, name));
      } else if (other.contains(plain)) {
        holds.add((code, name));
      }
    });
    int byCode((String, String) a, (String, String) b) {
      final length = a.$1.length - b.$1.length;
      return length != 0 ? length : a.$1.compareTo(b.$1);
    }

    return [
      ...begins..sort(byCode),
      ...holds..sort(byCode),
    ].take(most).toList();
  }
}

/// [name] as it is compared: as a search is ([searchKey]), without spaces
/// and the marks a list adds.
String _plain(String name) => searchKey(name).replaceAll(_listMarks, '');

final _listMarks = RegExp(r'[\s*.·]');

/// The code [typed] is, as the exchanges write it: 4 figures, or an ETF's
/// beginning with 00, a letter after either; or six characters of a real
/// estate trust (01), a note (02), a receipt (91) or a preferred share
/// (2887Z1); null for none.
String? stockCodeIn(String typed) {
  final plain = _plain(typed).toUpperCase();
  return _code.hasMatch(plain) ? plain : null;
}

final _code = RegExp(
  r'^(?:[1-9]\d{3}(?:[A-Z]|Z\d)?|00\d{2,4}[A-Z]?|01\d{3}T|'
  r'02\d{3}[\dBLRS]|91\d{4})$',
);
