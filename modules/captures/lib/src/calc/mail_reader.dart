import 'package:ledger_entries/model.dart' show homeCode;
import 'package:ledger_entries/model/capture.dart';
import 'package:ledger_entries/rules.dart' show captureIssues;

import '../model/words.dart';
import 'bank_words.dart';
import 'mail.dart';

/// The mails that are read, each with how: a bank's is added once there is
/// a sample of it (docs/ui-redesign/auto-import-samples.md). Its name is
/// what a purchase read from it keeps ([CaptureSource.from]).
enum MailReader {
  cathayMail(
    'cathaybk.com.tw',
    MailWords.cathaySubject,
    CaptureWords.cathayMail,
    _cathay,
  );

  const MailReader(this.domain, this.subject, this.label, this._read);

  /// Where the bank writes from: the name its addresses end in, as the
  /// machine that sends them is not always the same one.
  final String domain;

  /// What the subject carries.
  final String subject;

  /// Where a purchase heard of through it is said to come from.
  final String label;

  final List<_Told> Function(String text) _read;

  /// What finds these mails, those that came since [since], in Gmail's own
  /// search box: thrown away or not, as many a person does with them once
  /// seen, but never what Gmail holds for spam.
  String searchSince(DateTime since) =>
      'in:anywhere -in:spam from:$domain subject:$subject '
      'after:${since.millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond}';

  /// Whether [mail], found, is one: a search is not held to the letter.
  bool reads(Mail mail) =>
      (mail.from.endsWith('@$domain') || mail.from.endsWith('.$domain')) &&
      mail.subject.contains(subject);

  /// The purchases [mail] tells of, each by the mail's id and its place in
  /// it ([mailOf]). One in words not known, such as a refund, is not
  /// guessed at: its own words are kept ([Capture.text]) for the person
  /// to read; and of a mail with none that is known, its subject.
  List<Capture> purchasesIn(Mail mail) {
    final told = _read(mail.text);
    return [
      if (told.isEmpty) _unread(mail, 0, mail.subject),
      for (final (i, one) in told.indexed)
        _purchase(mail, i, one) ?? _unread(mail, i, one.words),
    ];
  }

  /// What stands for the mail [id], found and opened on [day], when it came
  /// in a form no reader gets to: its subject, for the person to look for.
  Capture unreadable(String id, DateTime day) => _unread(
    Mail(id: id, from: '', at: day, subject: subject, text: ''),
    0,
    subject,
  );

  /// The id of the mail a purchase's [source] is; null for one of another
  /// reader.
  String? mailOf(CaptureSource source) =>
      source.from == name ? source.id.split(_place).first : null;

  static const _place = '.';

  CaptureSource _source(Mail mail, int place) =>
      CaptureSource('${mail.id}$_place$place', name);

  Capture? _purchase(Mail mail, int place, _Told told) {
    final _Told(:amount, :at) = told;
    if (amount == null || at == null) return null;
    final source = _source(mail, place);
    final read = Capture(
      id: source.id,
      amount: amount,
      at: at,
      merchant: shopName(told.shop),
      lastFour: told.lastFour,
      kind: told.kind.isEmpty ? null : told.kind,
      sources: [source],
    );
    return captureIssues(read, currency: homeCode).isEmpty ? read : null;
  }

  Capture _unread(Mail mail, int place, String text) {
    final source = _source(mail, place);
    return Capture(
      id: source.id,
      amount: 0,
      at: mail.at,
      merchant: '',
      text: text,
      sources: [source],
    );
  }
}

/// A purchase as a mail tells of it: null for an [amount] or a time not
/// written as its reader knows them, and all of it in the bank's own
/// [words].
final class _Told {
  const _Told({
    required this.amount,
    required this.at,
    required this.lastFour,
    required this.shop,
    required this.kind,
    required this.words,
  });

  final int? amount;
  final DateTime? at;
  final String? lastFour;
  final String shop;
  final String kind;
  final String words;
}

final _cathayCard = RegExp(MailWords.cathayCard);
final _ntDollars = RegExp(r'^NT\$\s*(\d[\d,]*)$');
final _day = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})$');
final _minute = RegExp(r'^(\d{1,2}):(\d{2})$');

/// The purchases of 國泰世華's daily mail ([MailWords.cathaySubject]): each
/// cell under the head of its column, so one more or in another order does
/// not put a figure in another's place.
List<_Told> _cathay(String text) {
  final told = <({String? digits, Map<String, String> cells})>[];
  String? digits;
  List<String>? heads;
  for (final line in text.split('\n')) {
    if (_cathayCard.firstMatch(line) case final card?) {
      digits = card[1];
      continue;
    }
    final cells = line.split('\t');
    if (cells.contains(MailWords.cathayDay)) {
      told.add((digits: digits, cells: {}));
      heads = cells;
    } else if (cells.contains(MailWords.cathayAmount)) {
      heads = cells;
    } else if (heads != null && told.isNotEmpty) {
      for (final (i, head) in heads.indexed) {
        if (i < cells.length) told.last.cells[head] = cells[i];
      }
      heads = null;
    }
  }
  return [
    for (final (:digits, :cells) in told)
      _Told(
        amount: switch (_ntDollars.firstMatch(
          cells[MailWords.cathayAmount] ?? '',
        )) {
          final found? => int.tryParse(found[1]!.replaceAll(',', '')),
          null => null,
        },
        at: _when(
          cells[MailWords.cathayDay] ?? '',
          cells[MailWords.cathayMinute] ?? '',
        ),
        lastFour: digits,
        shop: cells[MailWords.cathayShop] ?? '',
        kind: cells[MailWords.cathayKind] ?? '',
        words: cells.values.where((w) => w.isNotEmpty).join(' '),
      ),
  ];
}

/// The minute [day] (`2026/12/20`) and [minute] (`16:53`) tell of; null
/// when either is written otherwise, or is none of the calendar's.
DateTime? _when(String day, String minute) =>
    switch ((_day.firstMatch(day), _minute.firstMatch(minute))) {
      (final d?, final m?) => minuteOf([
        for (final part in [d[1], d[2], d[3], m[1], m[2]]) int.parse(part!),
      ]),
      _ => null,
    };
