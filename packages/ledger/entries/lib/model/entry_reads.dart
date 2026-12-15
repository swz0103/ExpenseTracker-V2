/// How many times an entry's date or amount has been read: a count of the
/// work done over the entries, the same on any machine, which the perf
/// gates hold (review 148). Counted only while asserts run, as in tests:
/// a release build reads the fields and counts nothing.
abstract final class EntryReads {
  static var _count = 0;

  /// The reads since the last [reset].
  static int get count => _count;

  static void reset() => _count = 0;

  /// [value], as an entry's getter hands it out: counted while asserts
  /// run.
  static T read<T>(T value) {
    assert(() {
      _count++;
      return true;
    }());
    return value;
  }
}
