import 'package:storage/storage.dart';

import '../../diagnostics/error_log.dart' show CarriedProblem, ErrorLog;
import 'book_migrations.dart';

/// From this many rows a book kept by an earlier version is brought up
/// on a worker ([bringUpBookApart]), as it is then read there: below it
/// the steps take less than a frame here.
const bringUpApartFrom = 2000;

/// Brings the book in [store] up ([bringUpBook]) where it suits its
/// size: here for a small book, on a worker from [bringUpApartFrom] rows.
Future<void> bringUpOpened(
  EncryptedDatabase store, {
  required DateTime today,
}) async {
  if (store.count > bringUpApartFrom) {
    return bringUpBookApart(store, today: today);
  }
  bringUpBook(store, today: today);
}

/// [bringUpBook] on a worker isolate, through the same connection
/// ([EncryptedDatabase.writingApart]), so the screen's isolate is never
/// held still by it (review 112, R112-5: step 9 took 2.2 s at 100,000
/// entries on a computer). The same one transaction, rolled back whole
/// when a step throws, which is thrown here. What the steps noted in the
/// diagnostics log there is kept in the app's ([ErrorLog.adopt]).
/// [steps] are sent to the worker: plain functions, as [bookSteps] are.
Future<void> bringUpBookApart(
  EncryptedDatabase store, {
  required DateTime today,
  List<BookStep>? steps,
}) async {
  final noted = await store.writingApart(_bringingUp(today, steps));
  ErrorLog.instance.adopt(noted);
}

/// The work of [bringUpBookApart], sent to the worker: it carries
/// [today] and [steps], nothing else. What it noted comes back with it.
Future<List<CarriedProblem>> Function(ApartStore) _bringingUp(
  DateTime today,
  List<BookStep>? steps,
) => (store) async {
  bringUpBook(store, today: today, steps: steps);
  return ErrorLog.instance.carried;
};
