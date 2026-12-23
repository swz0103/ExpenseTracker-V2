/// Whether the person's Gmail is read for the mails their bank writes of
/// each purchase, which they turn on through Google's own screens; tells
/// when that changes, as Flutter's `Listenable` does.
abstract interface class MailAccess {
  /// Whether this app can read mail at all: not the preview's phone, nor a
  /// build given to others (D213).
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
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}

  @override
  void addListener(void Function() listener) {}

  @override
  void removeListener(void Function() listener) {}
}
