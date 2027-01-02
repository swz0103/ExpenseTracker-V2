import 'dart:math' as math;
import 'dart:typed_data';

import '../data_exchange/file_text.dart' show big5Text;
import 'pdf_file.dart';
import 'pdf_values.dart';

/// The letters of a font: how the codes of some words are told apart, what
/// each stands for and how wide it is, in thousandths of its size.
final class PdfLetters {
  const PdfLetters({
    required this.codesOf,
    required this.says,
    required this.widthOf,
    this.spaces = false,
  });

  final Iterable<int> Function(Uint8List codes) codesOf;
  final String Function(int code) says;
  final num Function(int code) widthOf;

  /// Whether its codes are of one byte, so what is added between words is
  /// added after a space.
  final bool spaces;
}

/// Stands for a letter the font does not tell.
const unknownLetter = '\ufffd';

/// The most codes two bytes can write.
const _mostCodes = 0x10000;

/// What keeping the width of a code, or what it stands for, takes.
const _keeping = 10;

/// The letters of [font]; null for one whose codes do not say what they
/// stand for. Without [every], only of the fonts of many letters that map
/// each themselves.
PdfLetters? lettersOf(PdfFile file, PdfDict font, {required bool every}) {
  if (font case {'Subtype': PdfName(name: 'Type0')}) {
    return _manyOf(file, font, every: every);
  }
  return every ? _plainOf(file, font) : null;
}

/// A font of many letters, as Chinese is written in.
PdfLetters? _manyOf(PdfFile file, PdfDict font, {required bool every}) {
  final about = file.dictOf(file.listOf(font['DescendantFonts']).firstOrNull);
  final widths = _widthsOf(file, file.listOf(about['W']));
  final usual = switch (file.follow(about['DW'])) {
    final num width => width,
    _ => 1000,
  };
  if (font['ToUnicode'] case final map?) {
    final says = _saysOf(file, file.contentOf(map));
    return PdfLetters(
      codesOf: _pairs,
      says: (code) => says[code] ?? unknownLetter,
      widthOf: (code) => widths[code] ?? usual,
    );
  }
  final written = switch (file.follow(font['Encoding'])) {
    PdfName(:final name) when every => name,
    _ => '',
  };
  // A font every reader has, named and not in the file: its codes are
  // letters already, and its widths go by the font's own numbers, which
  // start with the narrow letters in their order.
  num widthOf(String says) {
    final letter = says.isEmpty ? 0 : says.codeUnitAt(0);
    return letter > 0x7e ? usual : widths[letter - 0x1f] ?? 500;
  }

  final reads = switch (written) {
    _ when _unicode.hasMatch(written) => (
      codesOf: _pairs,
      says: String.fromCharCode,
    ),
    _ when written.startsWith('ET') && written.contains('-B5-') => (
      codesOf: _big5Codes,
      says: _big5Says,
    ),
    _ => null,
  };
  if (reads == null) return null;
  return PdfLetters(
    codesOf: reads.codesOf,
    says: reads.says,
    widthOf: (code) => widthOf(reads.says(code)),
  );
}

/// A font of at most 256 letters, each a byte.
PdfLetters _plainOf(PdfFile file, PdfDict font) {
  final map = font['ToUnicode'];
  final says = map == null
      ? _differences(file, font)
      : _saysOf(file, file.contentOf(map));
  final first = switch (file.follow(font['FirstChar'])) {
    final int first => first,
    _ => 0,
  };
  final widths = file.listOf(font['Widths']);
  final base = switch (file.follow(font['BaseFont'])) {
    PdfName(:final name) => name,
    _ => '',
  };
  // The fonts every reader has may leave their widths out: a figure's, and
  // that of what stands between figures.
  final even = base.contains('Courier');
  int usual(int code) => even
      ? 600
      : ' ,./:'.codeUnits.contains(code)
      ? 278
      : 556;
  return PdfLetters(
    codesOf: (codes) => codes,
    says: (code) =>
        says[code] ?? (map == null ? String.fromCharCode(code) : unknownLetter),
    widthOf: (code) => switch (code < first
        ? null
        : file.follow(widths.elementAtOrNull(code - first))) {
      final num width when width > 0 => width,
      _ => usual(code),
    },
    spaces: true,
  );
}

/// The ways of writing whose codes are Unicode's own, of any script.
final _unicode = RegExp(r'^Uni[A-Z]+\d*-(UCS2|UTF16)-');

Iterable<int> _pairs(Uint8List codes) sync* {
  for (var i = 0; i + 1 < codes.length; i += 2) {
    yield codes[i] * 256 + codes[i + 1];
  }
}

Iterable<int> _big5Codes(Uint8List codes) sync* {
  for (var i = 0; i < codes.length; i++) {
    final lead = codes[i];
    yield lead > 0x80 && i + 1 < codes.length ? lead * 256 + codes[++i] : lead;
  }
}

String _big5Says(int code) =>
    big5Text(code > 0xff ? [code ~/ 256, code % 256] : [code]) ?? unknownLetter;

/// The letters a plain font has in place of the usual ones, by their
/// codes: only those a figure, a date or a price is written in, and those
/// named by their number.
Map<int, String> _differences(PdfFile file, PdfDict font) {
  final says = <int, String>{};
  var code = 0;
  for (final one in file.listOf(file.dictOf(font['Encoding'])['Differences'])) {
    file.work.spend(_keeping);
    if (one is int) code = one;
    if (one case PdfName(:final name)) {
      says[code++] =
          _named[name] ??
          (name.length == 1 ? name : null) ??
          _byNumber(name) ??
          unknownLetter;
    }
  }
  return says;
}

/// What a letter named `uni5143` is.
String? _byNumber(String name) {
  final number = name.startsWith('uni') && name.length == 7
      ? int.tryParse(name.substring(3), radix: 16)
      : null;
  return number == null ? null : String.fromCharCode(number);
}

const _named = {
  'space': ' ', 'zero': '0', 'one': '1', 'two': '2', 'three': '3', //
  'four': '4', 'five': '5', 'six': '6', 'seven': '7', 'eight': '8',
  'nine': '9', 'comma': ',', 'period': '.', 'slash': '/', 'hyphen': '-',
  'minus': '-', 'colon': ':', 'parenleft': '(', 'parenright': ')',
  'percent': '%', 'asterisk': '*', 'plus': '+', 'dollar': r'$',
};

/// The widths a font lists: a first code with the widths from it on, or
/// a first and a last with the one width of them all. A run is taken as
/// far as there are codes, and not over and over: a small file could else
/// keep the phone at it for minutes.
Map<int, num> _widthsOf(PdfFile file, List<Object?> listed) {
  final widths = <int, num>{};
  var told = 0;
  for (var i = 0; i + 1 < listed.length;) {
    final first = listed[i];
    final second = file.follow(listed[i + 1]);
    if (first is! int) break;
    if (second is List) {
      file.work.spend(second.length * _keeping);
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
        file.work.spend(_keeping);
        widths[code] = width;
      }
      i += 3;
    }
  }
  return widths;
}

/// What each code stands for, as a font's `ToUnicode` maps them: one by
/// one, or a run of codes from a first letter on.
Map<int, String> _saysOf(PdfFile file, Uint8List map) {
  int code(Uint8List bytes) => bytes.fold(0, (n, byte) => n * 256 + byte);
  String text(Uint8List bytes, [int on = 0]) => String.fromCharCodes([
    for (var i = 0; i + 1 < bytes.length; i += 2)
      bytes[i] * 256 + bytes[i + 1] + (i + 3 >= bytes.length ? on : 0),
  ]);
  final says = <int, String>{};
  // The one text of a run is written again for each code of it.
  void keep(int code, String letters) {
    file.work.spend(_keeping + 4 * letters.length);
    says[code] = letters;
  }

  var mapped = 0;
  final values = PdfValues(map, work: file.work);
  final held = <Object?>[];
  while (!values.atEnd) {
    final value = values.value();
    if (value is! PdfWord) {
      if (held.length > 4 * _mostCodes) {
        throw const FormatException('a font of too many letters');
      }
      held.add(value);
      continue;
    }
    if (value.word == 'endbfchar') {
      for (var i = 0; i + 1 < held.length; i += 2) {
        if ((held[i], held[i + 1]) case (
          final Uint8List from,
          final Uint8List to,
        )) {
          keep(code(from), text(to));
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
            keep(first + k, switch (held[i + 2]) {
              // Before the lists: these are one as well.
              final Uint8List start => text(start, k),
              final List<Object?> each when k < each.length =>
                switch (each[k]) {
                  final Uint8List one => text(one),
                  _ => unknownLetter,
                },
              _ => unknownLetter,
            });
          }
        }
      }
    }
    held.clear();
  }
  return says;
}
