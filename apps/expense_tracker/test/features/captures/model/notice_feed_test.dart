import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/features/captures/model/notice_feed.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Phone implements NoticePort {
  bool? answer = false;
  var opened = 0;

  @override
  Future<bool> allowed() async => answer ?? (throw StateError('no answer'));

  @override
  Future<void> openSettings() async => opened++;
}

/// Whether the phone's notices are read, as the app knows it.
void main() {
  test(
    'is offered once the phone answers, and told only when it changes',
    () async {
      final phone = _Phone();
      final feed = NoticeFeed(phone);
      addTearDown(feed.dispose);
      var told = 0;
      feed.addListener(() => told++);
      expect((feed.offered, feed.on), (false, false));
      await feed.refresh();
      expect((feed.offered, feed.on, told), (true, false, 1));
      await feed.refresh();
      expect(told, 1);
      phone.answer = true;
      await feed.refresh();
      expect((feed.on, told), (true, 2));
      await feed.openSettings();
      expect(phone.opened, 1);
    },
  );

  test('a phone that cannot say is noted, and leaves it as it was', () async {
    final phone = _Phone()..answer = null;
    final feed = NoticeFeed(phone);
    addTearDown(feed.dispose);
    final before = ErrorLog.instance.entries.length;
    await feed.refresh();
    expect(feed.offered, isFalse);
    expect(ErrorLog.instance.entries, hasLength(before + 1));
  });

  test('an answer after the ledger closed is let go', () async {
    final feed = NoticeFeed(_Phone());
    final asked = feed.refresh();
    feed.dispose();
    await asked;
    expect(feed.offered, isFalse);
  });
}
