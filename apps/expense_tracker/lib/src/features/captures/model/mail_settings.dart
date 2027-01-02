import 'package:core/time/utc_days.dart';
import 'package:ledger_captures/ledger_captures.dart' show MailReader;

import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [MailSettings] to follow.
enum MailTopic {
  /// Whether the person's Gmail is read, from which day on, and whether
  /// the files in it open.
  reading,
}

/// What the files of one kind of mail open with ([password], null while
/// there is none), and whether that [opened] one. One kind knows nothing
/// of another's.
final class _Key {
  String? password;
  var opened = false;

  void turn(String? to) {
    password = to;
    opened = false;
  }
}

/// Whether the person's Gmail is read (從 Gmail 帶入), kept on this phone in
/// a file of its own (`StateFolder`): the leave is this phone's, so a
/// restored book does not turn it on on another. What was read is in the
/// book.
final class MailSettings extends SavedState<MailTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its file (`StateFolder.keep`).
  MailSettings() : super(MailTopic.values);

  static const savedAs = StatePart(
    'mail',
    keys: [
      'mailSince',
      'mailReadOn',
      'mailBill',
      'billOpened',
      'tradesSince',
      'tradesOpened',
      'mailTries',
    ],
    privateKeys: ['billPassword', 'tradesPassword'],
  );

  DateTime? _since;
  DateTime? _readOn;
  String? _billRead;
  DateTime? _tradesSince;
  final _bills = _Key();
  final _trades = _Key();
  var _tries = const <String, int>{};

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _since = _day(json.text('mailSince'));
    _readOn = _day(json.text('mailReadOn'));
    _billRead = json.text('mailBill');
    _bills.opened = json.json['billOpened'] == true;
    _tradesSince = _day(json.text('tradesSince'));
    _trades.opened = json.json['tradesOpened'] == true;
    final tries = json.object('mailTries');
    _tries = {
      for (final id in tries?.json.keys ?? const <String>[])
        id: ?tries?.whole(id),
    };
  }

  @override
  bool readPrivate(JsonFields json) {
    final trades = json.text('tradesPassword');
    if (!json.json.containsKey('billPassword')) return false;
    _bills.password = json.text('billPassword');
    _trades.password = trades;
    return true;
  }

  /// The day [text] says; null for none, which leaves the reading off.
  static DateTime? _day(String? text) => switch (text) {
    final text? => switch (DateTime.tryParse(text)) {
      final day? => dayOf(day),
      null => null,
    },
    null => null,
  };

  static String? _text(DateTime? day) =>
      day?.toIso8601String().substring(0, 'yyyy-mm-dd'.length);

  @override
  Map<String, Object?> get plainFields => {
    'mailSince': ?_text(_since),
    'mailReadOn': ?_text(_readOn),
    'mailBill': ?_billRead,
    if (_bills.opened) 'billOpened': true,
    'tradesSince': ?_text(_tradesSince),
    if (_trades.opened) 'tradesOpened': true,
    if (_tries.isNotEmpty) 'mailTries': _tries,
  };

  /// The passwords, which are who the person is: sealed, or not kept.
  @override
  Map<String, Object?> get privateFields => {
    'billPassword': _bills.password,
    'tradesPassword': ?passwordOf(MailReader.cathayTrades),
  };

  @override
  bool get noPrivate =>
      MailReader.values.every((reader) => passwordOf(reader) == null);

  @override
  List<Object?> of(MailTopic topic) => switch (topic) {
    MailTopic.reading => [
      _since,
      for (final reader in MailReader.values) passwordOf(reader),
    ],
  };

  /// The first day whose mails are read; null while none are.
  DateTime? get since => _since;

  /// The day the mails were last all read; null when they never were.
  DateTime? get readOn => _readOn;

  /// What the files of [reader]'s mails open with; null for one whose
  /// mails are not [MailReader.locked].
  _Key? _keyOf(MailReader reader) => switch (reader) {
    MailReader.cathayBill => _bills,
    MailReader.cathayTrades => _trades,
    MailReader.cathayMail || MailReader.invoiceMail => null,
  };

  /// What the files of [reader]'s mails open with; null while none was
  /// given, and none is read. An older version keeps the one of the
  /// statements of trades, but not that they are read: there is none then.
  String? passwordOf(MailReader reader) =>
      reader == MailReader.cathayTrades && _tradesSince == null
      ? null
      : _keyOf(reader)?.password;

  /// Whether that has opened one: it is the person's then, whatever else
  /// does not open with it.
  bool hasOpened(MailReader reader) => _keyOf(reader)?.opened ?? false;

  /// The first day whose statements of trades are read; null while the
  /// person does not have them read.
  DateTime? get tradesSince => _tradesSince;

  /// The mail of the last bill read that told nothing the book lacks.
  String? get billRead => _billRead;

  /// Opens the bills with [password] from now on; null reads none.
  void openBillsWith(String? password) => change(() {
    privateChosen = true;
    _bills.turn(password);
    _billRead = null;
  });

  /// Reads the statements of trades from [since] on, opened with
  /// [password]; a day already set stays.
  void readTrades(DateTime since, String password) => change(() {
    privateChosen = true;
    _trades.turn(password);
    _tradesSince ??= since;
  });

  /// Reads no statement any more, and lets go of what they open with.
  void stopTrades() => change(_stopTrades);

  void _stopTrades() {
    if (_trades.password != null) privateChosen = true;
    _trades.turn(null);
    _tradesSince = null;
  }

  /// Lets go of a password that opened none of [reader]'s files, and of no
  /// other: it is to be asked for again.
  void letGoOf(MailReader reader) => reader == MailReader.cathayBill
      ? openBillsWith(null)
      : change(() {
          privateChosen = true;
          _keyOf(reader)?.turn(null);
        });

  /// Notes that the password opened one of [reader]'s files.
  void opened(MailReader reader) {
    final key = _keyOf(reader);
    if (key?.password != null && !key!.opened) change(() => key.opened = true);
  }

  /// Notes that the bill of the mail [id] was read and told nothing new.
  void readBill(String id) => change(() => _billRead = id);

  /// How often the mail [id] was tried and not read to its end: Gmail did
  /// not give it, or the app ended as it was read.
  int triesOf(String id) => _tries[id] ?? 0;

  /// Notes a try of the mail [id], before what can go wrong with it.
  void tryMail(String id) =>
      change(() => _tries = {..._tries, id: triesOf(id) + 1});

  /// Notes that the mail [id] is done with, read or given up.
  void endTries(String id) {
    if (_tries.containsKey(id)) {
      change(() => _tries = {..._tries}..remove(id));
    }
  }

  /// Reads the mails from the day [since] on; one already set stays.
  void turnOn(DateTime since) => change(() => _since ??= since);

  /// Reads no more, and lets go of what the files open with.
  void turnOff() => change(() {
    if (_bills.password != null) privateChosen = true;
    _bills.turn(null);
    _billRead = null;
    _stopTrades();
    _since = null;
    _readOn = null;
    _tries = const {};
  });

  /// Notes that every mail that came before [day] was read.
  void readUpTo(DateTime day) => change(() => _readOn = day);
}
