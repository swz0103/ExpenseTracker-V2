import 'dart:math' as math;
import 'dart:typed_data';

import 'pdf_file.dart';
import 'pdf_values.dart';

/// Words on a page: [text], from [left] to [right], on the line [y] over
/// the page's foot, in the points a PDF counts in.
final class PdfWords {
  const PdfWords(
    this.text, {
    required this.left,
    required this.right,
    this.y = 0,
  });

  final String text;
  final double left;
  final double right;
  final double y;

  /// Whether it stands over or under [other], in part at least.
  bool inColumnOf(PdfWords other) => left < other.right && right > other.left;
}

/// The lines of each page of [file], from the top, each with its words
/// from the left. Words turned on their side are left out, and so is what
/// is in letters that do not say what they stand for, such as a barcode.
List<List<List<PdfWords>>> linesOf(PdfFile file) => [
  for (final page in file.pages) _lines(_Page(file, page).read()),
];

/// How far apart, in points, words of one line may stand in height.
const _sameLine = 1.5;

/// How much of a letter's height may stand between two of one word.
const _gap = 0.25;

List<List<PdfWords>> _lines(List<_Shown> shown) {
  shown.sort((a, b) => b.y.compareTo(a.y));
  final lines = <List<_Shown>>[];
  for (final one in shown) {
    if (lines.isEmpty || lines.last.first.y - one.y > _sameLine) lines.add([]);
    lines.last.add(one);
  }
  return [for (final line in lines) _joined(line)];
}

/// The [line]'s pieces from the left, those that follow one another as one:
/// a word can be drawn a letter at a time.
List<PdfWords> _joined(List<_Shown> line) {
  line.sort((a, b) => a.left.compareTo(b.left));
  final words = <PdfWords>[];
  for (final (:text, :left, :right, :y, :size) in line) {
    final last = words.lastOrNull;
    if (last != null && left - last.right < size * _gap) {
      words.last = PdfWords(
        last.text + text,
        left: last.left,
        right: right,
        y: last.y,
      );
    } else {
      words.add(PdfWords(text, left: left, right: right, y: y));
    }
  }
  return words;
}

/// A piece of text as it was drawn, in letters `size` high.
typedef _Shown = ({
  String text,
  double left,
  double right,
  double y,
  double size,
});

/// How a drawing is scaled, turned and moved: a point's `x` and `y` go to
/// `a*x + c*y + e` and `b*x + d*y + f`.
final class _Placing {
  const _Placing(this.a, this.b, this.c, this.d, this.e, this.f);

  const _Placing.moved(double x, double y) : this(1, 0, 0, 1, x, y);

  static const none = _Placing.moved(0, 0);

  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double f;

  /// This one within [outer].
  _Placing within(_Placing outer) => _Placing(
    a * outer.a + b * outer.c,
    a * outer.b + b * outer.d,
    c * outer.a + d * outer.c,
    c * outer.b + d * outer.d,
    e * outer.a + f * outer.c + outer.e,
    e * outer.b + f * outer.d + outer.f,
  );
}

/// The letters of a font: what each code stands for and how wide it is, in
/// thousandths of its size.
final class _Letters {
  const _Letters(this.says, this.widths, this.width);

  final Map<int, String> says;
  final Map<int, num> widths;

  /// That of a code not in [widths].
  final num width;
}

/// Draws the text of a page and keeps where each piece came to stand.
final class _Page {
  _Page(this._file, this._page);

  final PdfFile _file;
  final PdfDict _page;
  final _shown = <_Shown>[];
  final _fonts = <String, _Letters?>{};

  var _state = (
    page: _Placing.none,
    letters: null as _Letters?,
    size: 0.0,
    spacing: 0.0,
    scale: 1.0,
    leading: 0.0,
  );
  final _saved =
      <
        ({
          _Placing page,
          _Letters? letters,
          double size,
          double spacing,
          double scale,
          double leading,
        })
      >[];
  var _line = _Placing.none;
  var _at = _Placing.none;

  List<_Shown> read() {
    final contents = _file.follow(_page['Contents']);
    final parts = contents is List && contents is! Uint8List
        ? contents
        : [_page['Contents']];
    final drawn = BytesBuilder();
    for (final part in parts) {
      drawn
        ..add(_file.contentOf(part))
        ..addByte(0x20);
    }
    final values = PdfValues(drawn.takeBytes());
    final held = <Object?>[];
    while (!values.atEnd) {
      final value = values.value();
      if (value is PdfWord) {
        _draw(value.word, held);
        held.clear();
      } else {
        held.add(value);
      }
    }
    return _shown;
  }

  void _draw(String word, List<Object?> held) {
    double number(int i) => switch (held.elementAtOrNull(i)) {
      final num value => value.toDouble(),
      _ => 0,
    };
    _Placing placing() => _Placing(
      number(0),
      number(1),
      number(2),
      number(3),
      number(4),
      number(5), //
    );
    switch (word) {
      case 'q':
        _saved.add(_state);
      case 'Q':
        if (_saved.isNotEmpty) _state = _saved.removeLast();
      case 'cm':
        _set(page: placing().within(_state.page));
      case 'BT':
        _line = _at = _Placing.none;
      case 'Tf':
        if (held case [PdfName(:final name), ...]) {
          _set(
            letters: _fonts.putIfAbsent(name, () => _lettersOf(name)),
            size: number(1),
          );
        }
      case 'Tc':
        _set(spacing: number(0));
      case 'Tz':
        _set(scale: number(0) / 100);
      case 'TL':
        _set(leading: number(0));
      case 'Tm':
        _line = _at = placing();
      case 'Td':
        _next(number(0), number(1));
      case 'TD':
        _set(leading: -number(1));
        _next(number(0), number(1));
      case 'T*':
        _next(0, -_state.leading);
      case 'Tj' || "'" || '"':
        if (word != 'Tj') _next(0, -_state.leading);
        if (held.lastOrNull case final Uint8List codes) _show(codes);
      case 'TJ':
        for (final piece in _file.listOf(held.firstOrNull)) {
          if (piece is Uint8List) _show(piece);
          if (piece is num) _step(-piece / 1000 * _state.size);
        }
    }
  }

  void _set({
    _Placing? page,
    _Letters? letters,
    double? size,
    double? spacing,
    double? scale,
    double? leading,
  }) => _state = (
    page: page ?? _state.page,
    letters: size == null ? _state.letters : letters,
    size: size ?? _state.size,
    spacing: spacing ?? _state.spacing,
    scale: scale ?? _state.scale,
    leading: leading ?? _state.leading,
  );

  void _next(double x, double y) =>
      _line = _at = _Placing.moved(x, y).within(_line);

  /// Moves on along the line by [width].
  void _step(double width) =>
      _at = _Placing.moved(width * _state.scale, 0).within(_at);

  void _show(Uint8List codes) {
    final letters = _state.letters;
    if (letters == null) return;
    final from = _at.within(_state.page);
    final text = StringBuffer();
    var width = 0.0;
    for (var i = 0; i + 1 < codes.length; i += 2) {
      final code = codes[i] * 256 + codes[i + 1];
      text.write(letters.says[code] ?? _unknown);
      width +=
          (letters.widths[code] ?? letters.width) / 1000 * _state.size +
          _state.spacing;
    }
    _step(width);
    final words = text.toString();
    if (from.b.abs() > from.a.abs() || words.trim().isEmpty) return;
    _shown.add((
      text: words,
      left: from.e,
      right: _at.within(_state.page).e,
      y: from.f,
      size: _state.size * from.d.abs(),
    ));
  }

  /// The font the page calls [name]; null for one whose codes do not say
  /// what they stand for, or that is not of the kind these bills use.
  _Letters? _lettersOf(String name) {
    final resources = _file.dictOf(_page['Resources']);
    final font = _file.dictOf(_file.dictOf(resources['Font'])[name]);
    if (font case {
      'Subtype': PdfName(name: 'Type0'),
      'ToUnicode': final map?,
    }) {
      final about = _file.dictOf(
        _file.listOf(font['DescendantFonts']).firstOrNull,
      );
      return _Letters(
        _saysOf(_file.contentOf(map)),
        _widthsOf(_file.listOf(about['W'])),
        switch (_file.follow(about['DW'])) {
          final num width => width,
          _ => 1000,
        },
      );
    }
    return null;
  }

  /// The widths a font lists: a first code with the widths from it on, or
  /// a first and a last with the one width of them all. A run is taken as
  /// far as there are codes, and not over and over: a small file could else
  /// keep the phone at it for minutes.
  Map<int, num> _widthsOf(List<Object?> listed) {
    final widths = <int, num>{};
    var told = 0;
    for (var i = 0; i + 1 < listed.length;) {
      final first = listed[i];
      final second = _file.follow(listed[i + 1]);
      if (first is! int) break;
      if (second is List) {
        for (final (k, width) in second.indexed) {
          if (width is num) widths[first + k] = width;
        }
        i += 2;
      } else {
        final width = i + 2 < listed.length ? listed[i + 2] : null;
        if (second is! int || width is! num) break;
        final last = math.min(second, _mostCodes - 1);
        for (var code = math.max(first, 0); code <= last; code++) {
          if (++told > 2 * _mostCodes) {
            throw const FormatException('a font of too many widths');
          }
          widths[code] = width;
        }
        i += 3;
      }
    }
    return widths;
  }

  /// The most codes two bytes can write.
  static const _mostCodes = 0x10000;

  /// Stands for a letter the font does not tell.
  static const _unknown = '\ufffd';

  /// What each code stands for, as a font's `ToUnicode` maps them: one by
  /// one, or a run of codes from a first letter on.
  static Map<int, String> _saysOf(Uint8List map) {
    int code(Uint8List bytes) => bytes.fold(0, (n, byte) => n * 256 + byte);
    String text(Uint8List bytes, [int on = 0]) => String.fromCharCodes([
      for (var i = 0; i + 1 < bytes.length; i += 2)
        bytes[i] * 256 + bytes[i + 1] + (i + 3 >= bytes.length ? on : 0),
    ]);
    final says = <int, String>{};
    var mapped = 0;
    final values = PdfValues(map);
    final held = <Object?>[];
    while (!values.atEnd) {
      final value = values.value();
      if (value is! PdfWord) {
        held.add(value);
        continue;
      }
      if (value.word == 'endbfchar') {
        for (var i = 0; i + 1 < held.length; i += 2) {
          if ((held[i], held[i + 1]) case (
            final Uint8List from,
            final Uint8List to,
          )) {
            says[code(from)] = text(to);
          }
        }
      } else if (value.word == 'endbfrange') {
        for (var i = 0; i + 2 < held.length; i += 3) {
          if ((held[i], held[i + 1]) case (
            final Uint8List from,
            final Uint8List to,
          )) {
            final first = code(from);
            for (var k = 0; first + k <= code(to); k++) {
              if (++mapped > _mostCodes) {
                throw const FormatException('a font of too many letters');
              }
              says[first + k] = switch (held[i + 2]) {
                // Before the lists: these are one as well.
                final Uint8List start => text(start, k),
                final List<Object?> each when k < each.length =>
                  switch (each[k]) {
                    final Uint8List one => text(one),
                    _ => _unknown,
                  },
                _ => _unknown,
              };
            }
          }
        }
      }
      held.clear();
    }
    return says;
  }
}
