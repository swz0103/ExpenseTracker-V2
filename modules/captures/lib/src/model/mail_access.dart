/// Whether the files of one kind of mail open, which only the person's
/// password does: the bills of their card (信用卡帳單), or a broker's
/// statements (證券對帳單), each with a password of its own.
enum MailLock {
  /// There is no password for them: none is read.
  shut,

  /// The one given did not open the last, and is not kept.
  wrong,

  /// One is kept to open them with.
  open,
}

/// How many lines of a bill are new to the book, and how many it had
/// already, which are passed over.
typedef BillFound = ({int fresh, int known});

/// Whether the person's Gmail is read for the mails their bank writes of
/// each purchase, which they turn on through Google's own screens; tells
/// when that changes, as Flutter's `Listenable` does.
abstract interface class MailAccess {
  /// Whether this app can read mail at all: not the preview's phone, nor a
  /// build given to others.
  bool get offered;

  /// Whether it is on.
  bool get on;

  /// Whether mails are being read now.
  bool get busy;

  /// Why the last reading did not work, in words for the person; null when
  /// it did.
  String? get problem;

  /// Whether the [problem] stays until the person does something about it:
  /// not when the phone was only offline.
  bool get stuck;

  /// Asks Google for leave, showing its screens where it needs to, and
  /// reads the mails of the last days. Also after a [problem]. What went
  /// wrong is told as the [problem], not thrown.
  Future<void> connect();

  /// Reads no more. What was read stays in the book.
  Future<void> disconnect();

  /// Whether the bills of the person's card open.
  MailLock get bill;

  /// What the bill last read held; null while none was read since the
  /// password was given.
  BillFound? get billFound;

  /// Opens the bills with [password] from now on, and reads the last one;
  /// null reads none any more, and lets go of the password. One that does
  /// not open it is told as [bill], not thrown.
  Future<void> openBills(String? password);

  /// Whether the person has their broker's statements read, which is off
  /// until they turn it on ([openTrades]).
  bool get tradesOn;

  /// Whether those open.
  MailLock get trades;

  /// How many trades in shares were read since their password was given;
  /// null while no statement was.
  int? get tradesFound;

  /// As [openBills], for the broker's statements: [password] turns their
  /// reading on, null turns it off.
  Future<void> openTrades(String? password);

  /// [openTrades] with what the bills open with, for who says it is the
  /// same: it is never tried unasked. Nothing while there is none.
  Future<void> openTradesAsBills();

  /// Has [listener] told of each change, until it is removed.
  void addListener(void Function() listener);
  void removeListener(void Function() listener);
}

/// Where no mail is to be read: the web, a build given to others, a test.
final class NoMail implements MailAccess {
  const NoMail();

  @override
  bool get offered => false;

  @override
  bool get on => false;

  @override
  bool get busy => false;

  @override
  String? get problem => null;

  @override
  bool get stuck => false;

  @override
  MailLock get bill => MailLock.shut;

  @override
  BillFound? get billFound => null;

  @override
  Future<void> openBills(String? password) async {}

  @override
  bool get tradesOn => false;

  @override
  MailLock get trades => MailLock.shut;

  @override
  int? get tradesFound => null;

  @override
  Future<void> openTrades(String? password) async {}

  @override
  Future<void> openTradesAsBills() async {}

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}

  @override
  void addListener(void Function() listener) {}

  @override
  void removeListener(void Function() listener) {}
}
