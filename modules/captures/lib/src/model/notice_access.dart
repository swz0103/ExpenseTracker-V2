/// Whether the phone lets the app see its notices, which only the person
/// can turn on, in the phone's own settings; tells when that changes, as
/// Flutter's `Listenable` does (`accessChanges` in the feature).
abstract interface class NoticeAccess {
  /// Whether this phone can be asked at all: not the preview.
  bool get offered;

  /// Whether it is on.
  bool get on;

  /// Opens the phone's settings where it is turned on or off.
  Future<void> openSettings();

  /// Has [listener] told of each change, until it is removed.
  void addListener(void Function() listener);
  void removeListener(void Function() listener);
}

/// Where no phone is to be asked: the preview, and a test.
final class NoNotices implements NoticeAccess {
  const NoNotices();

  @override
  bool get offered => false;

  @override
  bool get on => false;

  @override
  Future<void> openSettings() async {}

  @override
  void addListener(void Function() listener) {}

  @override
  void removeListener(void Function() listener) {}
}
