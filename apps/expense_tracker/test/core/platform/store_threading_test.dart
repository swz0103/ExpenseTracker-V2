import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/platform/store_threading.dart';
import 'package:flutter_test/flutter_test.dart';

/// D41: a SQLite without threads is noted for 診斷, not passed over.
void main() {
  // Each test starts from an empty log: the log keeps at most 50 and
  // counts a repeat on the one before, so a difference would mislead.
  setUp(ErrorLog.instance.clear);

  test('the SQLite the tests run on has threads: nothing noted', () {
    expect(noteStoreThreading(), isTrue);
    expect(ErrorLog.instance.count, 0);
  });

  test('one without threads is noted and the app goes on', () {
    expect(noteStoreThreading(serialized: false), isFalse);
    expect(ErrorLog.instance.count, 1);
    expect(
      ErrorLog.instance.entries.first.$2,
      '啟動：資料庫執行緒模式：StateError: Bad state: SQLite is built without threads',
    );
  });
}
