/// A header of a mail, as Gmail hands it over.
typedef MailHeader = ({String name, String value});

/// Who a mail is from: the address alone, in small letters (empty for one
/// with none), and whether Gmail found the mail to be its domain's own.
typedef MailSender = ({String address, bool verified});

/// Who the mail with [headers], the topmost first, is from.
///
/// `From` is only what a sender wrote of itself. What stands by it is the
/// check Gmail made as the mail came (DMARC) and wrote over it in
/// `Authentication-Results` (RFC 8601): of these the topmost is the last
/// one written, and any other may have come with the mail. Without one that
/// says so in every part, the sender is not verified.
MailSender senderOf(List<MailHeader> headers) {
  final from = _named(headers, 'from');
  final address = mailAddress(from.firstOrNull ?? '');
  final found = _named(headers, 'authentication-results').firstOrNull;
  return (
    address: address,
    verified:
        from.length == 1 &&
        found != null &&
        _passed(found, address.split('@').last),
  );
}

List<String> _named(List<MailHeader> headers, String name) => [
  for (final h in headers)
    if (h.name.trim().toLowerCase() == name) h.value,
];

/// The address in a mail's `From`, such as `某銀行 <Card@Bank.example>`, in
/// small letters; one written alone is itself. What stands in the sender's
/// name is never it, also when it looks like one.
String mailAddress(String from) {
  final bare = _bare(from);
  final end = bare.lastIndexOf('>');
  final start = end < 0 ? -1 : bare.lastIndexOf('<', end);
  return (start < 0 ? bare : bare.substring(start + 1, end))
      .trim()
      .toLowerCase();
}

/// Who writes the results on a mail that comes to Gmail.
const _gmail = 'mx.google.com';

/// Whether [found], the results on a mail, are Gmail's, and say that it is
/// [domain]'s own: one result of DMARC and no more, a pass, for that domain
/// or the one it is a part of, whose rule it may go by.
bool _passed(String found, String domain) {
  final [by, ...results] = [
    for (final part in _bare(found).split(';')) _wordsIn(part),
  ];
  if (by.first != _gmail) return false;
  final checks = [
    for (final result in results)
      if (_dmarc.firstMatch(result.first) case final check?) (check, result),
  ];
  if (checks case [(final check, final result)] when check[1] == 'pass') {
    final of = [
      for (final word in result)
        if (word.startsWith(_checked))
          word.substring(_checked.length).split('@').last,
    ];
    return of.length == 1 &&
        of.single.isNotEmpty &&
        '.$domain'.endsWith('.${of.single}');
  }
  return false;
}

/// A result of DMARC, and what it was; with the method's version or not.
final _dmarc = RegExp(r'^dmarc(?:/\d+)?=(.*)$');

/// What it names the domain in `From` by.
const _checked = 'header.from=';

/// The words of a [part] of the results, in small letters, one at least;
/// what is said of a thing (`dmarc=pass`) is one, however it is spaced.
List<String> _wordsIn(String part) {
  var words = [
    for (final word in part.toLowerCase().split(_space))
      if (word.isNotEmpty) word,
  ].join(' ');
  for (final mark in const ['=', '/', '.']) {
    words = words.replaceAll(' $mark', mark).replaceAll('$mark ', mark);
  }
  return words.split(' ');
}

final _space = RegExp(r'\s');

/// [value], a header's, without the remarks in it (`(…)`, one in another or
/// not), and with nothing in its strings in quotes that parts one thing
/// from the next: neither can then be taken for what the header itself
/// says. Read over once, as a stranger can write it as long as they like.
String _bare(String value) {
  final bare = StringBuffer();
  // One that is never closed stands for itself, and so do all after it.
  final closes = {'"': true, '(': true};
  for (var at = 0; at < value.length;) {
    final mark = value[at];
    final end = closes[mark] ?? false ? _closed(value, at) : null;
    if (end != null) {
      bare.write(
        mark == '"'
            ? value.substring(at + 1, end - 1).replaceAll(_parting, '_')
            : ' ',
      );
      at = end;
    } else {
      if (closes.containsKey(mark)) closes[mark] = false;
      bare.write(mark);
      at++;
    }
  }
  return bare.toString();
}

final _parting = RegExp(r'[\s;=<>()"\\]');

/// Where what opens at [from] in [value], a string in quotes or a remark,
/// is closed; null when it never is.
int? _closed(String value, int from) {
  final quotes = value[from] == '"';
  var depth = 0;
  for (var at = from; at < value.length; at++) {
    switch (value[at]) {
      case r'\':
        at++;
      case '"' when quotes:
        if (at > from) return at + 1;
      case '(' when !quotes:
        depth++;
      case ')' when !quotes:
        if (--depth == 0) return at + 1;
    }
  }
  return null;
}
