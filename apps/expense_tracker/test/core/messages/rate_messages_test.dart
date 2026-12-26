import 'package:expense_tracker/src/core/messages/rate_messages.dart';
import 'package:expense_tracker/src/core/platform/sync_job.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('with rates kept from before, it says those are what is shown', () {
    expect(RateMessages.kept, '沒有連上，這是上次的匯率');
    expect(RateMessages.kept, isNot(SyncJob.offline));
    // The diagnostics tell the two downloads apart.
    expect(RateMessages.year, isNot(RateMessages.job));
  });
}
