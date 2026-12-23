import 'dart:math';
import 'dart:typed_data';

import 'pdf_lock.dart';
import 'pdf_values.dart';

/// Unpacks what was packed the way zip files are (zlib): the app's, as the
/// calculation knows no platform.
typedef Inflate = List<int> Function(List<int> packed);

/// What a stream of a PDF holds, packed and locked as the file has it, and
/// the object it is in.
final class _Stream {
  const _Stream(this.about, this.from, this.of);

  final PdfDict about;
  final int from;
  final PdfRef of;
}

/// The objects of the PDF [bytes], found by the table at its end, each
/// read when asked for: a bill is mostly pictures, which never are.
///
/// Reads what the bills read here are written as (PDF 1.4), and throws a
/// [FormatException] for a file written some other way.
final class PdfFile {
  /// Opens [bytes], with [password] where they are locked: a
  /// [WrongPassword] when that does not.
  PdfFile(this.bytes, {required this._inflate, String? password}) {
    _readTables();
    final lock = follow(_trailer['Encrypt']);
    if (lock is! PdfDict) return;
    if (password == null) throw const WrongPassword();
    final id = switch (follow(_trailer['ID'])) {
      [final Uint8List first, ...] => first,
      _ => Uint8List(0),
    };
    _lock = PdfLock.open(lock, password, id);
  }

  final Uint8List bytes;
  final Inflate _inflate;
  final _places = <int, int>{};
  final _trailer = <String, Object?>{};
  PdfLock? _lock;

  /// How far from the end the last table's place is written.
  static const _tail = 1024;

  /// The most pages a bill may have, and the most tables a file: one that
  /// names its own again would never end.
  static const _most = 64;

  void _readTables() {
    final end = String.fromCharCodes(bytes, max(0, bytes.length - _tail));
    final last = RegExp(r'startxref\s+(\d+)').allMatches(end).lastOrNull;
    Object? from = int.tryParse(last?[1] ?? '');
    for (var i = 0; from is int && i < _most; i++) {
      from = _readTable(from);
    }
    if (_places.isEmpty) throw const FormatException('a PDF without a table');
  }

  /// Notes where the objects of the table at [from] are, but for those a
  /// later one told of; where the table before it is, if any.
  Object? _readTable(int from) {
    if (!_within(from)) throw const FormatException('a PDF cut short');
    final values = PdfValues(bytes, from);
    if (values.value() case PdfWord(word: 'xref')) {
    } else {
      throw const FormatException('a PDF with a table of another kind');
    }
    while (!values.atEnd) {
      final first = values.value();
      if (first is! int) break;
      final count = values.value();
      if (count is! int) break;
      for (var i = 0; i < count && !values.atEnd; i++) {
        final place = values.value();
        values.value();
        final used = values.value();
        if (place is int && used is PdfWord && used.word == 'n') {
          _places.putIfAbsent(first + i, () => place);
        }
      }
    }
    final trailer = values.value();
    if (trailer is! PdfDict) return null;
    trailer.forEach((key, value) => _trailer.putIfAbsent(key, () => value));
    return trailer['Prev'];
  }

  bool _within(int place) => place >= 0 && place < bytes.length;

  /// [value], or what it refers to.
  Object? follow(Object? value) {
    if (value is! PdfRef) return value;
    final place = _places[value.number];
    if (place == null || !_within(place)) return null;
    final values = PdfValues(bytes, place);
    // Its number, its edition and `obj`.
    for (var i = 0; i < 3; i++) {
      values.value();
    }
    final read = values.value();
    if (read is! PdfDict) return read;
    if (values.value() case PdfWord(word: 'stream')) {
      // Its first byte is on the next line.
      var from = values.at;
      if (from < bytes.length && bytes[from] == 0x0d) from++;
      if (from < bytes.length && bytes[from] == 0x0a) from++;
      return _Stream(read, from, value);
    }
    return read;
  }

  /// The dictionary [value] is or refers to; empty for none.
  PdfDict dictOf(Object? value) => switch (follow(value)) {
    final PdfDict dict => dict,
    _Stream(:final about) => about,
    _ => const {},
  };

  /// The list [value] is or refers to; empty for none.
  List<Object?> listOf(Object? value) => switch (follow(value)) {
    final List<Object?> list when list is! Uint8List => list,
    _ => const [],
  };

  /// What the stream [value] refers to holds, opened and unpacked; empty
  /// for none.
  Uint8List contentOf(Object? value) {
    final stream = follow(value);
    if (stream is! _Stream) return Uint8List(0);
    final _Stream(:about, :from, :of) = stream;
    final length = follow(about['Length']);
    if (length is! int || length < 0 || from + length > bytes.length) {
      throw const FormatException('a PDF stream past its end');
    }
    final raw = Uint8List.sublistView(bytes, from, from + length);
    final open = _lock?.open(raw, of) ?? raw;
    final packed = switch (follow(about['Filter'])) {
      null => false,
      PdfName(name: 'FlateDecode') => true,
      [PdfName(name: 'FlateDecode')] => true,
      _ => throw const FormatException('a PDF stream packed another way'),
    };
    return packed ? Uint8List.fromList(_inflate(open)) : open;
  }

  /// The pages in order, each with what it takes from those over it.
  List<PdfDict> get pages {
    final found = <PdfDict>[];
    var walked = 0;
    void walk(PdfDict node, Object? resources) {
      // One that is over itself would never end.
      if (++walked > 2 * _most) throw const FormatException('a PDF of circles');
      final own = {'Resources': ?resources, ...node};
      final kids = listOf(node['Kids']);
      if (kids.isEmpty) return found.add(own);
      for (final kid in kids) {
        walk(dictOf(kid), own['Resources']);
      }
    }

    walk(dictOf(dictOf(_trailer['Root'])['Pages']), null);
    return found;
  }
}
