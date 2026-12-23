/// A mail as its sender wrote it: who it is [from] (the address alone, in
/// small letters), when it came ([at], the clock on the wall, in UTC as
/// every day of the book is), its [subject] and its [text], without the
/// page it was laid out as. Its [id] is the same however often it is read.
final class Mail {
  const Mail({
    required this.id,
    required this.from,
    required this.at,
    required this.subject,
    required this.text,
  });

  final String id;
  final String from;
  final DateTime at;
  final String subject;
  final String text;
}

/// The address in a mail's `From`, such as `某銀行 <Card@Bank.example>`, in
/// small letters; one written alone is itself.
String mailAddress(String from) =>
    (_bracketed.firstMatch(from)?[1] ?? from).trim().toLowerCase();

final _bracketed = RegExp('<([^<>]*)>');

/// The words of a mail laid out as the page [html]: a line for each
/// paragraph and each row of a table, its cells a space apart; none of
/// its styles, nor of what it says to a program.
String textOfPage(String html) {
  final words = html
      .replaceAll(_unseen, '')
      // A page's own line ends are spaces, as a browser shows them.
      .replaceAll(_space, ' ')
      .replaceAll(_lineEnd, '\n')
      .replaceAll(_cellEnd, ' ')
      .replaceAll(_tag, '')
      .replaceAllMapped(_entity, (m) => _character(m[1]!) ?? m[0]!);
  return [
    for (final line in words.split('\n'))
      if (line.replaceAll(_space, ' ').trim() case final line
          when line.isNotEmpty)
        line,
  ].join('\n');
}

final _unseen = RegExp(
  r'<!--.*?-->|<(style|script|head|title)\b.*?</\1\s*>',
  caseSensitive: false,
  dotAll: true,
);
final _lineEnd = RegExp(
  r'<br\b[^>]*>|</(p|div|tr|table|li|h[1-6])\s*>',
  caseSensitive: false,
);
final _cellEnd = RegExp(r'</t[dh]\s*>', caseSensitive: false);
final _tag = RegExp('<[^>]*>');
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
