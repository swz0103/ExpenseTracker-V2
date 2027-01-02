import 'dart:typed_data';

import 'pdf_file.dart';
import 'pdf_fonts.dart';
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
///
/// Only the letters of fonts that say so themselves are read, as a card's
/// bill is written in, unless [every]: then those of the plain fonts and of
/// the Chinese ones every reader has as well, and words with a space
/// between them stand apart, as in a table drawn a line at a time.
List<List<List<PdfWords>>> linesOf(PdfFile file, {bool every = false}) {
  final known = <int, PdfLetters?>{};
  return [
    for (final page in file.pages)
      _lines(_Page(file, page, known, every: every).read()),
  ];
}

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
  final words = <List<_Shown>>[];
  for (final one in line) {
    if (words.isEmpty ||
        !(one.left - words.last.last.right < one.size * _gap)) {
      words.add([]);
    }
    words.last.add(one);
  }
  return [
    for (final word in words)
      PdfWords(
        [for (final one in word) one.text].join(),
        left: word.first.left,
        right: word.last.right,
        y: word.first.y,
      ),
  ];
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

/// Draws the text of a page and keeps where each piece came to stand.
final class _Page {
  _Page(this._file, this._page, this._known, {required this._every});

  final PdfFile _file;
  final PdfDict _page;
  final bool _every;

  /// The fonts read already, by the numbers of their objects: most pages
  /// are written in the same few.
  final Map<int, PdfLetters?> _known;
  final _shown = <_Shown>[];
  var _fonts = <String, PdfLetters?>{};
  late var _resources = _file.dictOf(_page['Resources']);
  var _pieces = 0;

  /// The most pieces drawn on a page, one in another or not.
  static const _mostPieces = 500;

  /// What drawing a letter takes, and what keeping some together does.
  static const _letter = 10;
  static const _keeping = 200;

  /// The most values an operator may come after: none takes so many.
  static const _mostTaken = 100;

  var _state = (
    page: _Placing.none,
    letters: null as PdfLetters?,
    size: 0.0,
    spacing: 0.0,
    apart: 0.0,
    scale: 1.0,
    leading: 0.0,
  );
  final _saved =
      <
        ({
          _Placing page,
          PdfLetters? letters,
          double size,
          double spacing,
          double apart,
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
    _run(drawn.takeBytes());
    return _shown;
  }

  /// Draws what [drawn] says, a word after what it takes.
  void _run(Uint8List drawn) {
    final values = PdfValues(drawn, work: _file.work);
    final held = <Object?>[];
    while (!values.atEnd) {
      final value = values.value();
      if (value is PdfWord) {
        _draw(value.word, held);
        held.clear();
      } else {
        if (held.length == _mostTaken) held.clear();
        held.add(value);
      }
    }
  }

  /// Draws the piece the page calls [name], kept apart and drawn where the
  /// page says, with its own fonts.
  void _drawPiece(String name) {
    final piece = _file.dictOf(_resources['XObject'])[name];
    final about = _file.dictOf(piece);
    final sort = about['Subtype'];
    if (sort is! PdfName || sort.name != 'Form') return;
    // One that draws itself would never end.
    if (++_pieces > _mostPieces) {
      throw const FormatException('a PDF of circles');
    }
    final (state, resources, fonts) = (_state, _resources, _fonts);
    final own = _file.dictOf(about['Resources']);
    if (own.isNotEmpty) {
      _resources = own;
      _fonts = {};
    }
    if (_file.listOf(about['Matrix']) case [
      final num a,
      final num b,
      final num c,
      final num d, //
      final num e,
      final num f,
    ]) {
      _set(
        page: _Placing(
          a.toDouble(),
          b.toDouble(),
          c.toDouble(),
          d.toDouble(), //
          e.toDouble(),
          f.toDouble(),
        ).within(_state.page),
      );
    }
    _run(_file.contentOf(piece));
    _state = state;
    _resources = resources;
    _fonts = fonts;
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
      case 'Do' when _every:
        if (held case [PdfName(:final name)]) _drawPiece(name);
      case 'Tc':
        _set(spacing: number(0));
      case 'Tw':
        _set(apart: number(0));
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
    PdfLetters? letters,
    double? size,
    double? spacing,
    double? apart,
    double? scale,
    double? leading,
  }) => _state = (
    page: page ?? _state.page,
    letters: size == null ? _state.letters : letters,
    size: size ?? _state.size,
    spacing: spacing ?? _state.spacing,
    apart: apart ?? _state.apart,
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
    final text = StringBuffer();
    var from = _at;
    void keep() {
      _keep(text.toString(), from);
      text.clear();
      from = _at;
    }

    for (final code in letters.codesOf(codes)) {
      final says = letters.says(code);
      _file.work.spend(_letter + says.length);
      // A space parts the words where a whole line is drawn at once.
      final parts = _every && says.trim().isEmpty;
      if (parts) keep();
      _step(
        letters.widthOf(code) / 1000 * _state.size +
            _state.spacing +
            (letters.spaces && code == 0x20 ? _state.apart : 0),
      );
      parts ? from = _at : text.write(says);
    }
    keep();
  }

  /// Keeps [words], drawn from [start] to where the next would go.
  void _keep(String words, _Placing start) {
    final from = start.within(_state.page);
    _file.work.spend(_keeping);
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
  /// what they stand for, or that is not of the kind asked for.
  PdfLetters? _lettersOf(String name) {
    final font = _file.dictOf(_resources['Font'])[name];
    PdfLetters? read() => lettersOf(_file, _file.dictOf(font), every: _every);
    return font is PdfRef ? _known.putIfAbsent(font.number, read) : read();
  }
}
