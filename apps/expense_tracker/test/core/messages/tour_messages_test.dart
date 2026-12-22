import 'package:expense_tracker/src/core/messages/flow_messages.dart';
import 'package:expense_tracker/src/core/messages/settings_messages.dart';
import 'package:expense_tracker/src/core/messages/shell_messages.dart';
import 'package:expense_tracker/src/core/messages/start_messages.dart';
import 'package:expense_tracker/src/core/messages/tour_messages.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:flutter_test/flutter_test.dart';

/// The first page, the tour and 開始使用 name the pages as the app does
/// now: a page renamed (總覽 became 首頁, 2026-12-21) is renamed here too,
/// or a new person is sent to a name they will not find.
void main() {
  test('the tour gives the way to the backups by the names on the way', () {
    expect(
      TourWords.backupDetail,
      contains(
        '「${ShellWords.more} › ${SettingsWords.title} › '
        '${SettingsDestination.backup.label}」',
      ),
    );
  });

  test('nothing told to a new person says the old name of 首頁', () {
    for (final words in const [
      FlowWords.welcomeValue,
      FlowWords.startBalancesDetail,
      TourWords.recordTitle,
      TourWords.recordDetail,
      TourWords.summaryTitle,
      TourWords.summaryDetail,
      TourWords.backupTitle,
      TourWords.backupDetail,
      StartWords.close,
    ]) {
      expect(words, isNot(contains('總覽')), reason: words);
    }
  });
}
