import 'dart:math';
import 'dart:typed_data';

import 'pdf_lock.dart';
import 'pdf_streams.dart';
import 'pdf_values.dart';

/// Unpacks what was packed the way zip files are (zlib): the app's, as the
/// calculation knows no platform.
typedef Inflate = List<int> Function(List<int> packed);

/// What a stream of a PDF holds, packed and locked as the file has it, and
/// the object it is in; none for the table, which is never locked.
final class _Stream {
  const _Stream(this.about, this.from, this.of);

  final PdfDict about;
  final int from;
  final PdfRef? of;
}

/// The objects of the PDF [bytes], found by the table at its end, each
/// read when asked for: a bill is mostly pictures, which never are.
///
/// Reads files with a table of lines (to PDF 1.4) and with one packed in a
/// stream, the small objects packed together (since 1.5), and throws a
/// [FormatException] for a file written some other way, and for one that
/// takes more than its [work].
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

  /// What reading it, and then drawing its pages, may still take.
  final work = PdfWork();
  final _places = <int, int>{};

  /// Of an object packed with others, the stream that holds it and its
  /// turn there.
  final _packed = <int, (int, int)>{};

  /// The objects of each such stream read: what it holds, and where each
  /// of them starts.
  final _unpacked = <int, (Uint8List, List<int>)>{};
  final _trailer = <String, Object?>{};
  PdfLock? _lock;

  /// Whether its password opened it: one that is not locked needs none, and
  /// reads with any.
  bool get unlocked => _lock != null;

  /// How far from the end the last table's place is written.
  static const _tail = 1024;

  /// The most pages a file may have, and the most tables.
  static const _most = 200;

  /// What noting where an object is takes, and what opening a stream does
  /// over its bytes.
  static const _noting = 32;
  static const _opening = 500;

  /// What each byte of a stream takes to open, unpack and keep.
  static const _unpacking = 4;

  void _readTables() {
    final end = String.fromCharCodes(bytes, max(0, bytes.length - _tail));
    final last = RegExp(r'startxref\s+(\d+)').allMatches(end).lastOrNull;
    Object? from = int.tryParse(last?[1] ?? '');
    final read = <int>{};
    // One that names itself as the one before would never end.
    while (from is int && read.length < _most && read.add(from)) {
      from = _readTable(from);
    }
    if (_places.isEmpty && _packed.isEmpty) {
      throw const FormatException('a PDF without a table');
    }
  }

  /// Notes where the objects of the table at [from] are, but for those a
  /// later one told of; where the table before it is, if any.
  Object? _readTable(int from) {
    if (!_within(from)) throw const FormatException('a PDF cut short');
    final values = PdfValues(bytes, at: from, work: work);
    switch (values.value()) {
      case PdfWord(word: 'xref'):
        return _readLines(values);
      case int():
        return _readPacked(from);
      case _:
        throw const FormatException('a PDF with a table of another kind');
    }
  }

  Object? _readLines(PdfValues values) {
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
          _noted(first + i, () => _places[first + i] = place);
        }
      }
    }
    final trailer = values.value();
    if (trailer is! PdfDict) return null;
    trailer.forEach((key, value) => _trailer.putIfAbsent(key, () => value));
    // Written for programs of both kinds: the rest is in a stream.
    if (trailer['XRefStm'] case final int more when _within(more)) {
      _readPacked(more);
    }
    return trailer['Prev'];
  }

  /// A table in a stream: for each object how it is kept and where, in as
  /// many bytes as `W` says.
  Object? _readPacked(int from) {
    final table = _objectAt(from, null);
    if (table is! _Stream) {
      throw const FormatException('a PDF with a table of another kind');
    }
    final about = table.about;
    final sizes = [
      for (final size in listOf(about['W']))
        if (size is int && size >= 0 && size <= 8) size,
    ];
    if (sizes.length != 3) throw const FormatException('a PDF table of none');
    final [kinds, wheres, turns] = sizes;
    final row = kinds + wheres + turns;
    final held = _contentOf(table);
    final runs = listOf(about['Index'] ?? [0, about['Size']]);
    var at = 0;
    int figure(int size) {
      var n = 0;
      for (var i = 0; i < size; i++) {
        n = n * 256 + held[at++];
      }
      return n;
    }

    for (var i = 0; i + 1 < runs.length; i += 2) {
      final (first, count) = (runs[i], runs[i + 1]);
      if (first is! int || count is! int || row == 0) break;
      for (var k = 0; k < count && at + row <= held.length; k++) {
        final kind = kinds == 0 ? 1 : figure(kinds);
        final where = figure(wheres);
        final turn = figure(turns);
        final number = first + k;
        if (kind == 1) _noted(number, () => _places[number] = where);
        if (kind == 2) _noted(number, () => _packed[number] = (where, turn));
      }
    }
    about.forEach((key, value) => _trailer.putIfAbsent(key, () => value));
    return about['Prev'];
  }

  /// Takes what a table says of the object [number], unless a later table
  /// has told of it.
  void _noted(int number, void Function() take) {
    work.spend(_noting);
    if (!_places.containsKey(number) && !_packed.containsKey(number)) take();
  }

  bool _within(int place) => place >= 0 && place < bytes.length;

  /// [value], or what it refers to.
  Object? follow(Object? value) {
    if (value is! PdfRef) return value;
    if (_packed[value.number] case (final holder, final turn)) {
      return _unpackedAt(holder, turn);
    }
    final place = _places[value.number];
    if (place == null || !_within(place)) return null;
    return _objectAt(place, value);
  }

  /// The object written at [place], known as [of].
  Object? _objectAt(int place, PdfRef? of) {
    final values = PdfValues(bytes, at: place, work: work);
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
      return _Stream(read, from, of);
    }
    return read;
  }

  /// The object at its [turn] in the stream [holder].
  Object? _unpackedAt(int holder, int turn) {
    // One packed in another would never end.
    final place = _places[holder];
    if (place == null || !_within(place) || turn < 0) return null;
    final (held, starts) = _unpacked[holder] ??= _startsIn(
      _objectAt(place, PdfRef(holder, 0)),
    );
    final start = starts.elementAtOrNull(turn);
    if (start == null || start >= held.length) return null;
    return PdfValues(held, at: start, work: work).value();
  }

  /// What the stream [holder] holds, and where each object of it starts:
  /// written before the first, each after its number.
  (Uint8List, List<int>) _startsIn(Object? holder) {
    if (holder is! _Stream) return (Uint8List(0), const []);
    final held = _contentOf(holder);
    final (count, first) = (holder.about['N'], holder.about['First']);
    if (count is! int || first is! int || first < 0) {
      return (held, const []);
    }
    final values = PdfValues(held, work: work);
    final starts = <int>[];
    for (var i = 0; i < count && !values.atEnd; i++) {
      values.value();
      final start = values.value();
      if (start is! int || start < 0 || start > held.length) break;
      starts.add(first + start);
    }
    return (held, starts);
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
    return stream is _Stream ? _contentOf(stream) : Uint8List(0);
  }

  /// How many streams are being opened, each to tell how long the one
  /// before it is.
  var _deep = 0;

  /// How long [stream] is as the file has it.
  int _lengthOf(_Stream stream) {
    // Told in a stream that is told in this one again would never end.
    if (_deep > 4) throw const FormatException('a PDF of circles');
    _deep++;
    final length = follow(stream.about['Length']);
    _deep--;
    if (length is! int || length < 0 || length > bytes.length - stream.from) {
      throw const FormatException('a PDF stream past its end');
    }
    return length;
  }

  Uint8List _contentOf(_Stream stream) {
    final _Stream(:about, :from, :of) = stream;
    final length = _lengthOf(stream);
    work.spend(_opening + length * _unpacking);
    final raw = Uint8List.sublistView(bytes, from, from + length);
    var held = of == null ? raw : _lock?.open(raw, of) ?? raw;
    final filters = switch (follow(about['Filter'])) {
      null => const <Object?>[],
      final List<Object?> several => several,
      final one => [one],
    };
    final how = follow(about['DecodeParms']);
    for (final (i, filter) in filters.indexed) {
      held = switch (follow(filter)) {
        PdfName(name: 'FlateDecode') => unfoldRows(
          Uint8List.fromList(_inflate(held)),
          dictOf(
            how is List && how is! Uint8List ? how.elementAtOrNull(i) : how,
          ),
        ),
        PdfName(name: 'ASCII85Decode') => fromAscii85(held),
        _ => throw const FormatException('a PDF stream packed another way'),
      };
      work.spend(_opening + held.length * _unpacking);
    }
    return held;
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
