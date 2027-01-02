import 'dart:typed_data';

/// A name of a PDF, such as `/Type`, without its slash.
final class PdfName {
  const PdfName(this.name);

  final String name;
}

/// Where another object of the file is: its [number] and its [edition].
final class PdfRef {
  const PdfRef(this.number, this.edition);

  final int number;
  final int edition;
}

/// A word that is no value, such as `obj` or what a page is drawn with.
final class PdfWord {
  const PdfWord(this.word);

  final String word;
}

/// A dictionary, by its keys' names.
typedef PdfDict = Map<String, Object?>;

/// What reading one file may take, all of it together: its parts can name
/// one another as often as they like, so a small file could else keep the
/// phone at it for good, or fill it.
final class PdfWork {
  PdfWork([this._left = most]);

  /// In steps of about a byte read: half as much again as two hundred pages
  /// full of a table take, and seconds of a phone's time.
  static const most = 300 * 1000 * 1000;

  int _left;

  /// Takes [steps] off what is left; a [FormatException] when that is over.
  void spend(int steps) {
    if ((_left -= steps) < 0) {
      throw const FormatException('a PDF of too much work');
    }
  }
}

/// Reads the values written in [bytes] from [at] on: numbers, strings (as
/// their bytes), names, lists, dictionaries, references and words; what
/// that takes comes off the file's `work`.
final class PdfValues {
  PdfValues(this.bytes, {this.at = 0, PdfWork? work})
    : _work = work ?? PdfWork();

  final Uint8List bytes;
  final PdfWork _work;

  /// Where the next value is read from.
  int at;

  /// How deep lists and dictionaries may stand in one another: a file made
  /// to go deeper is not a bill.
  static const deepest = 40;
  var _depth = 0;

  /// What a value takes over its bytes: more in another, which is kept
  /// until all of that is read.
  int get _each => _depth == 0 ? 10 : 50;

  bool get atEnd {
    _skipBlank();
    return at >= bytes.length;
  }

  /// The next value, a reference to another object told as one; null for
  /// `null` and at the end ([atEnd]).
  Object? value() {
    final first = _next();
    if (first is! int || first < 0) return first;
    final after = at;
    // Looked at before they are read: a list read here and then once more,
    // with such a list in it, and so on, is read twice as often each time.
    if (!atEnd && _isDigit(bytes[at])) {
      final second = _next();
      if (second is int && !atEnd && bytes[at] == _refers) {
        final third = _next();
        if (third is PdfWord && third.word == 'R') return PdfRef(first, second);
      }
    }
    at = after;
    return first;
  }

  Object? _next() {
    if (atEnd) return null;
    final from = at;
    final c = bytes[at];
    if (c == _less && at + 1 < bytes.length && bytes[at + 1] == _less) {
      at += 2;
      _work.spend(_each);
      return _within(_dict);
    }
    if (c == _listOpen) {
      at++;
      _work.spend(_each);
      return _within(_list);
    }
    final value = _single(c);
    _work.spend(_each + at - from);
    return value;
  }

  /// The value that starts with [c] and holds no others.
  Object? _single(int c) {
    switch (c) {
      case _slash:
        at++;
        return PdfName(_letters());
      case _textOpen:
        at++;
        return _string();
      case _less:
        at++;
        return _hex();
    }
    if (_marks.contains(c)) {
      at++;
      return PdfWord(String.fromCharCode(c));
    }
    final word = _letters();
    return switch (word) {
      'true' => true,
      'false' => false,
      'null' => null,
      _ => num.tryParse(word) ?? PdfWord(word),
    };
  }

  T _within<T>(T Function() read) {
    if (++_depth > deepest) throw const FormatException('PDF nested too deep');
    final read0 = read();
    _depth--;
    return read0;
  }

  PdfDict _dict() {
    final dict = <String, Object?>{};
    while (!atEnd) {
      final key = _next();
      if (key is! PdfName) {
        // Its end is two marks, the first of them read.
        if (at < bytes.length && bytes[at] == _more) at++;
        break;
      }
      dict[key.name] = value();
    }
    return dict;
  }

  List<Object?> _list() {
    final list = <Object?>[];
    while (!atEnd) {
      if (bytes[at] == _listClose) {
        at++;
        break;
      }
      list.add(value());
    }
    return list;
  }

  Uint8List _hex() {
    final out = BytesBuilder();
    int? first;
    while (at < bytes.length) {
      final c = bytes[at++];
      if (c == _more) break;
      final digit = int.tryParse(String.fromCharCode(c), radix: 16);
      if (digit == null) continue;
      if (first == null) {
        first = digit;
      } else {
        out.addByte(first * 16 + digit);
        first = null;
      }
    }
    if (first != null) out.addByte(first * 16);
    return out.takeBytes();
  }

  Uint8List _string() {
    final out = BytesBuilder();
    var depth = 1;
    while (at < bytes.length) {
      final c = bytes[at++];
      if (c == _escape) {
        _escaped(out);
        continue;
      }
      if (c == _textOpen) depth++;
      if (c == _textClose && --depth == 0) break;
      out.addByte(c);
    }
    return out.takeBytes();
  }

  /// What stands after a `\`: a letter for a byte that cannot be typed, up
  /// to three octal digits, the end of a line that is none, or itself.
  void _escaped(BytesBuilder out) {
    if (at >= bytes.length) return;
    final c = bytes[at++];
    if (c == _return) {
      if (at < bytes.length && bytes[at] == _newLine) at++;
    } else if (_escapes[c] case final byte?) {
      out.addByte(byte);
    } else if (_isOctal(c)) {
      var code = c - _zero;
      for (var i = 0; i < 2 && at < bytes.length && _isOctal(bytes[at]); i++) {
        code = code * 8 + bytes[at++] - _zero;
      }
      out.addByte(code & 0xff);
    } else if (c != _newLine) {
      out.addByte(c);
    }
  }

  String _letters() {
    final from = at;
    while (at < bytes.length &&
        !_blank.contains(bytes[at]) &&
        !_marks.contains(bytes[at])) {
      at++;
    }
    return String.fromCharCodes(bytes, from, at);
  }

  void _skipBlank() {
    final from = at;
    while (at < bytes.length) {
      if (_blank.contains(bytes[at])) {
        at++;
      } else if (bytes[at] == _percent) {
        while (at < bytes.length &&
            bytes[at] != _newLine &&
            bytes[at] != _return) {
          at++;
        }
      } else {
        break;
      }
    }
    if (at > from) _work.spend(at - from);
  }

  static bool _isOctal(int c) => c >= _zero && c < _zero + 8;
  static bool _isDigit(int c) => c >= _zero && c < _zero + 10;

  static const _newLine = 0x0a;
  static const _return = 0x0d;
  static const _percent = 0x25;
  static const _textOpen = 0x28;
  static const _textClose = 0x29;
  static const _slash = 0x2f;
  static const _zero = 0x30;
  static const _less = 0x3c;
  static const _more = 0x3e;
  static const _refers = 0x52;
  static const _listOpen = 0x5b;
  static const _escape = 0x5c;
  static const _listClose = 0x5d;
  static const _blank = {0x00, 0x09, _newLine, 0x0c, _return, 0x20};
  static const _marks = {
    _textOpen, _textClose, _less, _more, _listOpen, _listClose, 0x7b, 0x7d, //
    _slash, _percent,
  };

  /// `\n`, `\r`, `\t`, `\b` and `\f`.
  static const _escapes = {
    0x6e: _newLine,
    0x72: _return,
    0x74: 0x09,
    0x62: 0x08,
    0x66: 0x0c,
  };
}
