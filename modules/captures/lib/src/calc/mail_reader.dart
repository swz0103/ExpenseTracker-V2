import 'dart:convert';
import 'dart:typed_data';

import 'package:domain/data_exchange.dart'
    show InvoiceRefusal, readInvoiceLines, shopName;
import 'package:domain/pdf.dart';
import 'package:ledger_entries/model.dart' show homeCode;
import 'package:ledger_entries/model/capture.dart';
import 'package:ledger_entries/rules.dart' show captureIssues;

import '../model/captures_book.dart';
import '../model/words.dart';
import 'bank_words.dart';
import 'bill.dart';
import 'bill_check.dart';
import '../model/mail_access.dart' show BillFound;
import 'mail.dart';

/// The note an e-invoice's entry takes, from the [items] bought and the
/// invoice's [number].
typedef InvoiceNote = String Function(List<String> items, String number);

/// What a mail is read with: what writes an e-invoice's note, what unpacks
/// a bill's file and the password it opens with, the book, as a bill tells
/// of a whole month and only what is not in it yet is asked about, and who
/// is told how much of it that was.
typedef MailDesk = ({
  InvoiceNote noteOf,
  Inflate inflate,
  String? billPassword,
  CapturesBook book,
  void Function(BillFound found) onBill,
});

/// The mails that are read, each with how: a bank's is added once there is
/// a sample of it (modules/captures/SAMPLES.md). Its name is
/// what a purchase read from it keeps ([CaptureSource.from]).
enum MailReader {
  cathayMail(
    'cathaybk.com.tw',
    MailWords.cathaySubject,
    CaptureWords.cathayMail,
    _cathay,
  ),

  /// The month's e-invoices on the person's carrier, in the file sent
  /// along on the 2nd of the next: the last such mail is looked for too as
  /// the reading is turned on.
  invoiceMail(
    'einvoice.nat.gov.tw',
    MailWords.invoiceSubject,
    CaptureWords.invoiceMail,
    _invoices,
    file: '.csv',
    before: Duration(days: 24),
  ),

  /// 國泰世華's bill of the month, in a file only the person's password
  /// opens. After the others, whose purchases it has again.
  cathayBill(
    'cathaybk.com.tw',
    MailWords.billSubject,
    CaptureWords.cathayBill,
    _bill,
    file: '.pdf',
    locked: true,
    before: Duration(days: 24),
  );

  const MailReader(
    this.domain,
    this.subject,
    this.label,
    this._read, {
    this.file,
    this.locked = false,
    this.before = Duration.zero,
  });

  /// The one [capture] was first heard of through; null for a notice's.
  static MailReader? of(Capture capture) =>
      values.asNameMap()[capture.sources.first.from];

  /// Where its sender writes from: the name its addresses end in, as the
  /// machine that sends them is not always the same one.
  final String domain;

  /// What the subject carries.
  final String subject;

  /// Where a purchase heard of through it is said to come from.
  final String label;

  /// How the name of the file ends that what it tells is in; null where
  /// that is in its own words.
  final String? file;

  /// Whether that opens only with a password ([MailDesk]).
  final bool locked;

  /// Whether what it tells has only its day: a file has no minutes.
  bool get dayAlone => file != null;

  /// How much longer ago than the others such a mail may have come and
  /// still be read, as the reading is turned on.
  final Duration before;

  final List<Capture>? Function(MailReader reader, Mail mail, MailDesk desk)
  _read;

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
  /// it ([mailOf]), read with [desk]. One in words not known, such as a
  /// refund, is not guessed at: its own words are kept ([Capture.text]) for
  /// the person to read; and of a mail with none that is known, its
  /// subject. Each says so when the mail may not be its sender's
  /// ([Capture.unverified]). Null when its file stayed shut: the password
  /// is not its.
  List<Capture>? purchasesIn(Mail mail, MailDesk desk) {
    try {
      final read = _read(this, mail, desk) ?? [_unread(mail, 0, mail.subject)];
      return mail.verified ? read : [for (final c in read) c.asUnverified()];
    } on WrongPassword {
      // Told by the null: the person is asked for it again.
      return null;
    }
  }

  /// The most purchases taken from one mail: more than the e-invoices of a
  /// month, the most any of them has.
  static const most = 500;

  List<Capture> _all(Mail mail, List<_Told> told) => [
    for (final (i, one) in told.take(most).indexed)
      _purchase(mail, i, one) ?? _unread(mail, i, one.words),
    ..._over(mail, told.length),
  ];

  /// What stands for those of the [count] purchases of [mail] past [most],
  /// for the person to look at there.
  List<Capture> _over(Mail mail, int count) => [
    if (count > most) _unread(mail, most, CaptureWords.mailOver(count - most)),
  ];

  /// What stands for the mail [id], found and opened on [day], when it came
  /// in a form no reader gets to: its subject, for the person to look for.
  Capture unreadable(String id, DateTime day) =>
      _unread(Mail(id: id, from: '', at: day, subject: subject), 0, subject);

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
    if ([
      told.shop,
      told.kind,
      ?told.invoice,
    ].any((words) => words.length > mostSaid)) {
      return null;
    }
    final source = _source(mail, place);
    final read = Capture(
      id: source.id,
      amount: amount,
      at: at,
      merchant: shopName(told.shop),
      lastFour: told.lastFour,
      kind: told.kind.isEmpty ? null : told.kind,
      invoice: told.invoice,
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
      text: cutShort(text),
      sources: [source],
    );
  }
}

/// A purchase as a mail tells of it: null for an [amount] or a time not
/// written as its reader knows them, and all of it in its sender's own
/// [words]; the note of an e-invoice ([invoice]).
final class _Told {
  const _Told({
    required this.amount,
    required this.at,
    required this.shop,
    required this.words,
    this.lastFour,
    this.kind = '',
    this.invoice,
  });

  final int? amount;
  final DateTime? at;
  final String? lastFour;
  final String shop;
  final String kind;
  final String? invoice;
  final String words;
}

final _cathayCard = RegExp(MailWords.cathayCard);
final _ntDollars = RegExp(r'^NT\$\s*(\d[\d,]*)$');
final _day = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})$');
final _minute = RegExp(r'^(\d{1,2}):(\d{2})$');

/// The purchases of 國泰世華's daily mail ([MailWords.cathaySubject]): each
/// cell under the head of its column, so one more or in another order does
/// not put a figure in another's place. Null for a mail with none.
List<Capture>? _cathay(MailReader reader, Mail mail, MailDesk _) {
  final told = <({String? digits, Map<String, String> cells})>[];
  String? digits;
  List<String>? heads;
  for (final line in mail.text.split('\n')) {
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
  if (told.isEmpty) return null;
  return reader._all(mail, [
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
  ]);
}

/// The minute [day] (`2026/12/20`) and [minute] (`10:24`) tell of; null
/// when either is written otherwise, or is none of the calendar's.
DateTime? _when(String day, String minute) =>
    switch ((_day.firstMatch(day), _minute.firstMatch(minute))) {
      (final d?, final m?) => minuteOf([
        for (final part in [d[1], d[2], d[3], m[1], m[2]]) int.parse(part!),
      ]),
      _ => null,
    };

/// The e-invoices of the file the ministry sends along, the same
/// lines a carrier's file has: voided ones and those of nothing left out,
/// and one that cannot be read told by its shop and number. Null for a
/// file laid out some other way, or none.
List<Capture>? _invoices(MailReader reader, Mail mail, MailDesk desk) {
  final text = utf8.decode(mail.file, allowMalformed: true);
  if (!text.contains(MailWords.invoiceHead)) return null;
  final (:invoices, :refused) = readInvoiceLines(text);
  final lines = text.split('\n');
  return reader._all(mail, [
    for (final i in invoices)
      _Told(
        amount: i.amount.minorUnits.toInt(),
        at: i.date.asUtcMidnight,
        shop: i.seller,
        invoice: desk.noteOf(i.items, i.number),
        words: '${i.seller} ${i.number}',
      ),
    for (final (:number, :seller, :line, :why) in refused)
      if (switch (why) {
        InvoiceRefusal.voided || InvoiceRefusal.repeated => false,
        InvoiceRefusal.badAmount => !_ofNothing.hasMatch(lines[line - 1]),
        _ => true,
      })
        _Told(amount: null, at: null, shop: seller, words: '$seller $number'),
  ]);
}

/// An invoice's line whose total, its eighth cell, is nothing: what was
/// bought was given away.
final _ofNothing = RegExp(r'^(?:[^|]*\|){7}\s*0+(?:\.0+)?\s*\|');

/// What the bill sent along has that the book does not ([newOn]). Null for
/// a file laid out some other way, or none.
List<Capture>? _bill(MailReader reader, Mail mail, MailDesk desk) {
  final CardBill? bill;
  try {
    final file = PdfFile(
      Uint8List.fromList(mail.file),
      inflate: desk.inflate,
      password: desk.billPassword,
    );
    bill = billOn(linesOf(file), sent: mail.at);
  } on FormatException {
    // Told as one that could not be read, by its subject.
    return null;
  }
  if (bill == null) return null;
  final CardBill(:lines, :off) = bill;
  final all = lines.length <= MailReader.most;
  return [
    ...newOn(
      all ? bill : (lines: lines.take(MailReader.most).toList(), off: null),
      desk.book,
      source: (place) => reader._source(mail, place),
      sent: mail.at,
      found: desk.onBill,
    ),
    ...reader._over(mail, lines.length),
  ];
}
