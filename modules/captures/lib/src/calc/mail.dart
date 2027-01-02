/// A mail as its sender wrote it: who it says it is [from] (the address
/// alone, in small letters) and whether that was [verified] (`senderOf`),
/// when it came ([at], the clock on the wall, in UTC as
/// every day of the book is), its [subject], its [text], without the page
/// it was laid out as, and the [file] sent along, where it is that one is
/// read. Its [id] is the same however often it is read.
final class Mail {
  const Mail({
    required this.id,
    required this.from,
    required this.at,
    required this.subject,
    this.verified = false,
    this.text = '',
    this.file = const [],
  });

  final String id;
  final String from;
  final bool verified;
  final DateTime at;
  final String subject;
  final String text;
  final List<int> file;

  /// This mail with the [file] that was asked for by itself.
  Mail withFile(List<int> file) => Mail(
    id: id,
    from: from,
    at: at,
    subject: subject,
    verified: verified,
    text: text,
    file: file,
  );
}

/// The most letters kept of what a mail says of one purchase, as of a
/// notice: no shop's name and no list of things bought takes as many.
const mostSaid = 500;

/// [words], or as much of its beginning as is kept ([mostSaid]).
String cutShort(String words) => words.length <= mostSaid
    ? words
    : String.fromCharCodes(words.runes.take(mostSaid));

/// The words of a mail laid out as the page [html]: a line for each
/// paragraph and each row of a table, its cells a tab apart, one left
/// blank between others kept so the rest stay in their columns; none of
/// its styles, nor of what it says to a program.
///
/// Read over once from its start: what would end a remark or a style and
/// is not there is looked for only once, as anyone can write a page.
String textOfPage(String html) {
  // A page's own line ends are spaces, as a browser shows them.
  final page = html.replaceAll(_space, ' ');
  final words = StringBuffer();
  final never = <String>{};

  /// Where what is left out, opened by [name], is over, looked for from
  /// [from] on; null when it never is.
  int? over(String name, int from) {
    if (never.contains(name)) return null;
    final end = _ends[name]!.allMatches(page, from).firstOrNull?.end;
    if (end == null) never.add(name);
    return end;
  }

  var at = 0;
  while (true) {
    final from = page.indexOf(_opens, at);
    final to = from < 0 ? -1 : page.indexOf('>', from);
    if (to < 0) break;
    words.write(page.substring(at, from));
    final end = switch (_unseen.matchAsPrefix(page, from)) {
      final opens? => over(opens[1]!.toLowerCase(), opens.end),
      null => null,
    };
    at = end ?? to + 1;
    if (end != null) continue;
    if (_lineEnd.matchAsPrefix(page, from) != null) words.write('\n');
    if (_cellEnd.matchAsPrefix(page, from) != null) words.write('\t');
  }
  words.write(page.substring(at));
  return [
    for (final line
        in words
            .toString()
            .replaceAllMapped(_entity, (m) => _character(m[1]!) ?? m[0]!)
            .split('\n'))
      if (_cells(line) case final line when line.isNotEmpty) line,
  ].join('\n');
}

/// [line] with one space for any of its spaces, but the tabs between its
/// cells, and nothing blank at its end.
String _cells(String line) =>
    [for (final cell in line.split('\t')) cell.replaceAll(_space, ' ').trim()]
        .join('\t')
        .trimRight();

/// What opens a tag or a remark: any other `<` is one of the words.
final _opens = RegExp('<[a-zA-Z/!?]');

/// What opens something that is not shown, and how each ends.
final _unseen = RegExp(
  r'<(!--|(?:style|script|head|title)\b)',
  caseSensitive: false,
);
final _ends = {
  '!--': RegExp('-->'),
  for (final name in const ['style', 'script', 'head', 'title'])
    name: RegExp('</$name\\s*>', caseSensitive: false),
};
final _lineEnd = RegExp(
  r'<br\b[^>]*>|</(p|div|tr|table|li|h[1-6])\s*>',
  caseSensitive: false,
);
final _cellEnd = RegExp(r'</t[dh]\s*>', caseSensitive: false);
final _space = RegExp(r'[\s\u00a0\u3000]+');
final _entity = RegExp('&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);');

/// The character an entity's [name] stands for; null for one not known.
String? _character(String name) {
  if (!name.startsWith('#')) return _named[name];
  final code = name[1].toLowerCase() == 'x'
      ? int.tryParse(name.substring(2), radix: 16)
      : int.tryParse(name.substring(1));
  return code == null || code > 0x10ffff ? null : String.fromCharCode(code);
}

const _named = {
  'nbsp': ' ',
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
};
