import 'package:expense_tracker/src/core/messages/scan_messages.dart';
import 'package:expense_tracker/src/core/platform/scan.dart';
import 'package:flutter_test/flutter_test.dart';

/// F66: each way the scanner can fail says what to do next.
void main() {
  test('each failure has its words', () {
    expect(
      {
        for (final failure in ScanFailure.values)
          failure: ScanMessages.failure(failure),
      },
      {
        ScanFailure.unavailable: '無法下載掃描器。請確認網路、儲存空間和 Google Play 服務，或直接手動輸入。',
        ScanFailure.busy: '掃描器已經開著',
        ScanFailure.failed: '沒有掃到。請再掃一次，或直接手動輸入。',
      },
    );
    expect(ScanMessages.preparing, '第一次使用要先下載掃描器，請稍候…');
    expect(ScanMessages.step, '掃發票');
  });
}
