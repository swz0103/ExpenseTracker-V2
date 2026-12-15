// The statements a Dart source file writes out, read from the source
// itself (encrypted_database_plans_test): every string literal, adjacent
// ones joined as Dart joins them, each interpolation taken as a `?`.

/// The SQL statements of [source]: its string literals (adjacent ones
/// joined) that start as a statement does, on one line each.
List<String> sqlStatements(String source) => [
  for (final text in _Literals(source).all())
    if (RegExp(
      r'^\s*(SELECT|INSERT|UPDATE|DELETE|REPLACE|WITH)\b',
      caseSensitive: false,
    ).hasMatch(text))
      text.replaceAll(RegExp(r'\s+'), ' ').trim(),
];

/// The schema statements of [source] (`CREATE …`), as written.
List<String> createStatements(String source) => [
  for (final text in _Literals(source).all())
    if (RegExp(r'^\s*CREATE\b').hasMatch(text)) text,
];

/// Goes through Dart source as the compiler reads it, as far as string
/// literals need: comments, raw and triple-quoted strings, escapes and
/// interpolations (code of their own, strings in it included).
final class _Literals {
  _Literals(this._s);

  final String _s;
  int _i = 0;
  final _found = <String>[];

  List<String> all() {
    _code(untilBrace: false);
    return _found;
  }

  bool _at(String text) => _s.startsWith(text, _i);

  bool _identifierAt(int i) =>
      i >= 0 && RegExp(r'[A-Za-z0-9_$]').hasMatch(_s[i]);

  /// Whether a string literal starts here (`r` prefix included).
  bool _stringStarts() {
    if (_at("'") || _at('"')) return true;
    return _at('r') &&
        !_identifierAt(_i - 1) &&
        _i + 1 < _s.length &&
        (_s[_i + 1] == "'" || _s[_i + 1] == '"');
  }

  /// Skips a comment here; whether there was one.
  bool _comment() {
    if (_at('//')) {
      final end = _s.indexOf('\n', _i);
      _i = end < 0 ? _s.length : end;
      return true;
    }
    if (_at('/*')) {
      var depth = 0;
      while (_i < _s.length) {
        if (_at('/*')) {
          depth++;
          _i += 2;
        } else if (_at('*/')) {
          depth--;
          _i += 2;
          if (depth == 0) break;
        } else {
          _i++;
        }
      }
      return true;
    }
    return false;
  }

  void _code({required bool untilBrace}) {
    var depth = 0;
    while (_i < _s.length) {
      if (_comment()) continue;
      if (_stringStarts()) {
        final text = StringBuffer(_string());
        // Adjacent literals are one string.
        for (;;) {
          final back = _i;
          while (_i < _s.length) {
            if (_comment()) continue;
            if (_s[_i].trim().isEmpty) {
              _i++;
              continue;
            }
            break;
          }
          if (_i < _s.length && _stringStarts()) {
            text.write(_string());
          } else {
            _i = back;
            break;
          }
        }
        _found.add('$text');
        continue;
      }
      final c = _s[_i];
      if (untilBrace) {
        if (c == '{') depth++;
        if (c == '}') {
          if (depth == 0) {
            _i++;
            return;
          }
          depth--;
        }
      }
      _i++;
    }
  }

  /// The literal starting here, each interpolation a `?`.
  String _string() {
    final raw = _at('r');
    if (raw) _i++;
    final quote = _s[_i];
    final triple = _at(quote * 3);
    final end = triple ? quote * 3 : quote;
    _i += end.length;
    final text = StringBuffer();
    while (_i < _s.length && !_at(end)) {
      final c = _s[_i];
      if (!raw && c == r'\') {
        // A quote, a backslash or a dollar escaped is itself; any other
        // escape is kept as written.
        final next = _s[_i + 1];
        text.write('\'"\\\$'.contains(next) ? next : _s.substring(_i, _i + 2));
        _i += 2;
      } else if (!raw && _at(r'${')) {
        _i += 2;
        _code(untilBrace: true);
        text.write('?');
      } else if (!raw && c == r'$' && _identifierAt(_i + 1)) {
        _i++;
        while (_i < _s.length && RegExp(r'[A-Za-z0-9_]').hasMatch(_s[_i])) {
          _i++;
        }
        text.write('?');
      } else {
        text.write(c);
        _i++;
      }
    }
    _i += end.length;
    return '$text';
  }
}
