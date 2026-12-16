import 'package:kernel/kernel.dart';

/// The whole comparisons of the journal with the figures the app shows
/// that found them the same, kept in the store beside the journal's mark
/// ([PostingStore.checked]): an opening at the same rules, revision,
/// build and day has nothing new to compare (review 138 R138-1). That is
/// not sampling (ADR-0014 point 2): any of the four changed, the whole
/// book is compared. The day counts since what the app shows is as of
/// today (a 預定 entry's day come, a price); a write to the journal lets
/// the kept comparison go with the mark. The quotes are not in the key
/// (review 142 LOW-4, ADR-0014 point 2): what moves with them (net
/// worth, a balance-sheet row) is valued by the app's own valuer on both
/// sides (`appValuer`), and the amounts under them (shares, balances in
/// their own currency) are compared apart, by the records alone.
final class JournalCompared {
  JournalCompared(this._store, this._rules);

  final PostingStore _store;

  /// The version of the posting rules (`journalRules`).
  final int _rules;

  /// The build of the app (`currentBuild`, the `APP_BUILD` define), set
  /// as the app is put together. 0, a build made by hand or a test's, is
  /// not known: nothing is kept, and every opening compares the whole
  /// book.
  int build = 0;

  /// Told as a whole comparison starts: a seam for a test or the bench
  /// to count what an opening saves (counted, not timed); none in the
  /// app, which keeps no count (review 142).
  void Function()? onWhole;

  /// Whether the store keeps a comparison of the book as it is now: at
  /// [revision], under these rules, by this build, on [today].
  bool holds(int revision, DateTime today) =>
      build != 0 && _store.checked == _of(revision, today);

  /// Keeps that the whole book was compared as of [revision] on [today]
  /// and found the same, unless the journal is not marked as of it.
  void keep(int revision, DateTime today) {
    if (build == 0 || _store.mark != (rules: _rules, revision: revision)) {
      return;
    }
    _store.transaction(() => _store.keepChecked(_of(revision, today)));
  }

  JournalCheck _of(int revision, DateTime today) => (
    rules: _rules,
    revision: revision,
    build: build,
    day: today.year * 10000 + today.month * 100 + today.day,
  );
}
