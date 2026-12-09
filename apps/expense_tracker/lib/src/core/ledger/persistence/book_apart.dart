import 'package:storage/storage.dart';

import '../../diagnostics/error_log.dart' show CarriedProblem, ErrorLog;
import 'book_migrations.dart';

/// From this many rows a book kept by an earlier version is brought up
/// on a worker ([bringUpBookApart]), as it is then read there: below it
/// the steps take less than a frame here. The book's reading on a worker
/// starts from the same size (`sql_ledger_data_source.dart` reads it).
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
/// diagnostics log there is kept in the app's ([ErrorLog.adopt]), when a
/// step throws too, as it is when the book is brought up here (R116-6).
/// [steps] are sent to the worker: plain functions, as [bookSteps] are.
Future<void> bringUpBookApart(
  EncryptedDatabase store, {
  required DateTime today,
  List<BookStep>? steps,
}) async {
  final List<CarriedProblem> noted;
  try {
    noted = await store.writingApart(_bringingUp(today, steps));
  } on _StepFailed catch (failed) {
    // Thrown on as the step threw it, once what it noted is kept; a
    // damaged page is told as damage, as the store tells it of work
    // done here or apart, so the book's damage handling (D94, D102)
    // sees it (review 117, R117-2).
    ErrorLog.instance.adopt(failed.noted);
    if (EncryptedDatabase.damageIn(failed.error)) {
      throw const StorageUnavailable(StorageProblem.damaged);
    }
    Error.throwWithStackTrace(failed.error, failed.stack);
  }
  ErrorLog.instance.adopt(noted);
}

/// The work of [bringUpBookApart], sent to the worker: it carries
/// [today] and [steps], nothing else. What it noted comes back with it,
/// with what a step threw when one did ([_StepFailed]).
Future<List<CarriedProblem>> Function(ApartStore) _bringingUp(
  DateTime today,
  List<BookStep>? steps,
) => (store) async {
  try {
    bringUpBook(store, today: today, steps: steps);
  } catch (error, stack) {
    throw _StepFailed(error, stack, ErrorLog.instance.carried);
  }
  return ErrorLog.instance.carried;
};

/// What a step threw on the worker, with what the steps before it had
/// noted there: [bringUpBookApart] keeps [noted], then throws [error].
final class _StepFailed implements Exception {
  const _StepFailed(this.error, this.stack, this.noted);

  final Object error;
  final StackTrace stack;
  final List<CarriedProblem> noted;
}
