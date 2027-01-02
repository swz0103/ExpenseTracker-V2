import 'package:core/time/utc_days.dart';

import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/saved_state.dart';

/// The part of [MailSettings] to follow.
enum MailTopic {
  /// Whether the person's Gmail is read, from which day on, and whether
  /// the bills in it open.
  reading,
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
    keys: ['mailSince', 'mailReadOn', 'mailBill', 'billOpened', 'mailTries'],
    privateKeys: ['billPassword'],
  );

  DateTime? _since;
  DateTime? _readOn;
  String? _billRead;
  String? _billPassword;
  var _billOpened = false;
  var _tries = const <String, int>{};

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _since = _day(json.text('mailSince'));
    _readOn = _day(json.text('mailReadOn'));
    _billRead = json.text('mailBill');
    _billOpened = json.json['billOpened'] == true;
    final tries = json.object('mailTries');
    _tries = {
      for (final id in tries?.json.keys ?? const <String>[])
        id: ?tries?.whole(id),
    };
  }

  @override
  bool readPrivate(JsonFields json) {
    if (!json.json.containsKey('billPassword')) return false;
    _billPassword = json.text('billPassword');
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
    if (_billOpened) 'billOpened': true,
    if (_tries.isNotEmpty) 'mailTries': _tries,
  };

  /// The bill's password, which is who the person is: sealed, or not kept.
  @override
  Map<String, Object?> get privateFields => {'billPassword': _billPassword};

  @override
  bool get noPrivate => _billPassword == null;

  @override
  List<Object?> of(MailTopic topic) => switch (topic) {
    MailTopic.reading => [_since, _billPassword],
  };

  /// The first day whose mails are read; null while none are.
  DateTime? get since => _since;

  /// The day the mails were last all read; null when they never were.
  DateTime? get readOn => _readOn;

  /// What the bills of the person's card open with; null while none was
  /// given, and none is read.
  String? get billPassword => _billPassword;

  /// Whether that has opened one: it is the person's then, whatever else
  /// does not open with it.
  bool get billOpened => _billOpened;

  /// The mail of the last bill read that told nothing the book lacks.
  String? get billRead => _billRead;

  /// Opens the bills with [password] from now on; null reads none.
  void openBillsWith(String? password) => change(() {
    privateChosen = true;
    _billPassword = password;
    _billOpened = false;
    _billRead = null;
  });

  /// Notes that the password opened a bill.
  void openedBill() {
    if (_billPassword != null && !_billOpened) {
      change(() => _billOpened = true);
    }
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

  /// Reads no more, and lets go of what the bills open with.
  void turnOff() => change(() {
    if (_billPassword != null) privateChosen = true;
    _billPassword = null;
    _billOpened = false;
    _billRead = null;
    _since = null;
    _readOn = null;
    _tries = const {};
  });

  /// Notes that every mail that came before [day] was read.
  void readUpTo(DateTime day) => change(() => _readOn = day);
}
