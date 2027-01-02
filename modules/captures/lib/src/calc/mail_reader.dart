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

/// What a broker's statement tells of: each trade and its day, midnight
/// UTC, and how many more rows there are that no trade was read from.
typedef TradesTold = ({
  List<({DateTime day, CaptureTrade trade})> trades,
  int unread,
});

/// The trades on a broker's statement, opened; null for a file with nothing
/// that heads any.
typedef TradesReader = TradesTold? Function(PdfFile file);

/// What a mail is read with: what writes an e-invoice's note, what unpacks
/// a file and the password it opens with, and what reads a statement.
typedef MailDesk = ({
  InvoiceNote noteOf,
  Inflate inflate,
  String? password,
  TradesReader readTrades,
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
  ),

  /// 國泰綜合證券's statement of a day's trades in shares, in a file only the
  /// person's password opens, one apart from the bill's.
  cathayTrades(
    'cathaysec.com.tw',
    MailWords.tradesSubject,
    CaptureWords.cathayTrades,
    _trades,
    file: '.pdf',
    locked: true,
    unreadAs: CaptureWords.tradesUnread,
  );

  const MailReader(
    this.domain,
    this.subject,
    this.label,
    this._read, {
    this.file,
    this.locked = false,
    this.before = Duration.zero,
    this.unreadAs,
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

  /// What is told of one that cannot be read; null for its own subject.
  final String? unreadAs;

  final MailRead? Function(MailReader reader, Mail mail, MailDesk desk) _read;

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

  /// What [mail] tells of, each purchase by the mail's id and its place in
  /// it ([mailOf]), read with [desk]: work for a thread of its own. One in
  /// words not known, such as a refund, is not guessed at: its own words
  /// are kept ([Capture.text]) for the person to read; and of a mail with
  /// none that is known, its subject ([unread]). Null when its file stayed
  /// shut: the password is not its.
  MailRead? read(Mail mail, MailDesk desk) {
    try {
      return _read(this, mail, desk) ?? _Purchases(mail, [_subjectOf(mail)]);
    } on WrongPassword {
      // Told by the null: the person is asked for it again.
      return null;
    }
  }

  /// The most purchases taken from one mail: more than the e-invoices of a
  /// month, the most any of them has.
  static const most = 500;

  MailRead _all(Mail mail, List<_Told> told) => _Purchases(mail, [
    for (final (i, one) in told.take(most).indexed)
      _purchase(mail, i, one) ?? _unread(mail, i, one.words),
    ..._over(mail, told.length),
  ]);

  /// What stands for those of the [count] purchases of [mail] past [most],
  /// for the person to look at there.
  List<Capture> _over(Mail mail, int count) => [
    if (count > most) _unread(mail, most, CaptureWords.mailOver(count - most)),
  ];

  /// What stands for a [mail] that cannot be read: its subject, for the
  /// person to look for, or [unreadAs].
  Capture unread(Mail mail) =>
      mail.verified ? _subjectOf(mail) : _subjectOf(mail).asUnverified();

  /// What stands for the mail [id], looked for on [day], when it did not
  /// come: nothing of it is known but what it was looked for by.
  Capture unreadable(String id, DateTime day) =>
      unread(Mail(id: id, from: '', at: day, subject: subject));

  Capture _subjectOf(Mail mail) => _unread(mail, 0, unreadAs ?? mail.subject);

  /// The id of the mail a purchase's [source] is; null for one of another
  /// reader.
  String? mailOf(CaptureSource source) =>
      source.from == name ? source.id.split(_place).first : null;

  static const _place = '.';

  /// The id of what is at [place] of the mail [mail].
  static String idAt(String mail, Object place) => '$mail$_place$place';

  /// The mail [source] is in and its place there, as [idAt] wrote them; one
  /// of no mail is at the first place of its own.
  static ({String mail, int place}) placeOf(CaptureSource source) {
    final at = source.id.lastIndexOf(_place);
    final place = at < 0 ? null : int.tryParse(source.id.substring(at + 1));
    return place == null
        ? (mail: source.id, place: 0)
        : (mail: source.id.substring(0, at), place: place);
  }

  CaptureSource _source(Mail mail, int place) =>
      CaptureSource(idAt(mail.id, place), name);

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
    return _sound(read);
  }

  /// The [trade] of [day] at [place] of [mail]; null for one no entry could
  /// be.
  Capture? _trade(Mail mail, int place, DateTime day, CaptureTrade trade) {
    if (trade.name.length > mostSaid) return null;
    final source = _source(mail, place);
    final read = Capture.traded(
      id: source.id,
      at: day,
      trade: trade,
      text: CaptureWords.tradeText(
        trade.name.isEmpty ? trade.code ?? '' : trade.name,
        trade.shares,
        trade.amount,
        sell: trade.sell,
      ),
      sources: [source],
    );
    return _sound(read);
  }

  /// [read], null where the book would not keep it.
  static Capture? _sound(Capture read) =>
      captureIssues(read, currency: homeCode).isEmpty ? read : null;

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

/// What a mail was read as ([MailReader.read]), still to be held against the
/// book.
sealed class MailRead {
  const MailRead(this._mail, {this.unlocked = false});

  final Mail _mail;

  /// Whether the password opened its file: it is the right one, then.
  final bool unlocked;

  /// The purchases to ask about in [book]: all of them, but of a bill,
  /// which tells of a whole month, only what is not in it yet; how much of
  /// it that was goes to [onBill]. Each says so when the mail may not be
  /// its sender's ([Capture.unverified]).
  List<Capture> newIn(
    CapturesBook book, {
    void Function(BillFound found)? onBill,
  }) {
    final all = _newIn(book, onBill);
    return _mail.verified ? all : [for (final c in all) c.asUnverified()];
  }

  List<Capture> _newIn(
    CapturesBook book,
    void Function(BillFound found)? onBill,
  );
}

final class _Purchases extends MailRead {
  const _Purchases(super._mail, this._all, {super.unlocked});

  final List<Capture> _all;

  @override
  List<Capture> _newIn(
    CapturesBook book,
    void Function(BillFound found)? onBill,
  ) => _all;
}

final class _Billed extends MailRead {
  const _Billed(super._mail, this._reader, this._bill, {super.unlocked});

  final MailReader _reader;
  final CardBill _bill;

  @override
  List<Capture> _newIn(
    CapturesBook book,
    void Function(BillFound found)? onBill,
  ) {
    final CardBill(:lines, :off) = _bill;
    return [
      ...newOn(
        (
          lines: lines.take(MailReader.most).toList(),
          off: lines.length > MailReader.most ? null : off,
        ),
        book,
        source: (place) => _reader._source(_mail, place),
        sent: _mail.at,
        found: onBill,
      ),
      ..._reader._over(_mail, lines.length),
    ];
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
MailRead? _cathay(MailReader reader, Mail mail, MailDesk _) {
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
MailRead? _invoices(MailReader reader, Mail mail, MailDesk desk) {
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

/// The bill sent along, without the file; its subject alone for one laid
/// out some other way, or none.
MailRead _bill(MailReader reader, Mail mail, MailDesk desk) {
  final alone = mail.withFile(const []);
  final (:read, :unlocked) = _opened(
    mail,
    desk,
    (file) => billOn(linesOf(file), sent: mail.at),
  );
  return read == null
      ? _Purchases(alone, [reader._subjectOf(mail)], unlocked: unlocked)
      : _Billed(alone, reader, read, unlocked: unlocked);
}

/// The trades on the statement sent along, without the file. Of a row that
/// was not read only how many there are is told, as its words say more
/// than the trade; and so is a statement with none.
MailRead _trades(MailReader reader, Mail mail, MailDesk desk) {
  final (:read, :unlocked) = _opened(mail, desk, desk.readTrades);
  final told = <Capture>[];
  if (read == null) {
    told.add(reader._subjectOf(mail));
  } else {
    final (:trades, :unread) = read;
    var left = unread;
    for (final (i, (:day, :trade)) in trades.take(MailReader.most).indexed) {
      final one = reader._trade(mail, i, day, trade);
      one == null ? left++ : told.add(one);
    }
    told.addAll(reader._over(mail, trades.length));
    if (left > 0 || told.isEmpty) {
      told.add(
        reader._unread(
          mail,
          MailReader.most + 1,
          left > 0 ? CaptureWords.tradesLeft(left) : CaptureWords.noTrades,
        ),
      );
    }
  }
  return _Purchases(mail.withFile(const []), told, unlocked: unlocked);
}

/// What [read] makes of the file of [mail] once it is open, null for none
/// or one that is no such file, and whether the password opened it.
({T? read, bool unlocked}) _opened<T>(
  Mail mail,
  MailDesk desk,
  T? Function(PdfFile file) read,
) {
  var unlocked = false;
  try {
    final file = PdfFile(
      Uint8List.fromList(mail.file),
      inflate: desk.inflate,
      password: desk.password,
    );
    unlocked = file.unlocked;
    return (read: read(file), unlocked: unlocked);
  } on FormatException {
    // Told as one that could not be read.
    return (read: null, unlocked: unlocked);
  }
}
