import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/layout.dart';

import 'ledger_listeners_test.dart' show codeOf;

/// Nothing follows every setting (review 32, 3.3b): no part of the saved
/// choices (`SavedState`: the app's `Preferences` and each feature's) is a
/// `Listenable` as a whole, so the type itself refuses
/// `listenable: preferences` and `preferences.addListener`; each page or
/// job follows `watch(topics)`, the parts it reads. A backup noted in the
/// background (its own part) then plans no reminders and writes no widget,
/// and a theme chosen builds no backup card.
///
/// Each file that follows the settings is listed in [_following] with the
/// parts it follows; one new, or one following other parts, is found here
/// and must be listed with why.
void main() {
  test('the settings as a whole cannot be followed', () {
    final choices = SavedChoices();
    for (final part in <Object>[
      choices.app,
      choices.lock,
      choices.reminders,
      choices.backup,
      choices.overview,
      choices.updates,
      choices.holdingNames,
      choices.accounts,
    ]) {
      expect(part, isNot(isA<Listenable>()), reason: '${part.runtimeType}');
    }
  });

  test('each file follows only the parts listed for it', () {
    final found = <String, Set<String>>{};
    for (final f in Layout.screenFiles()) {
      final path = f.path.replaceAll(r'\', '/');
      final code = codeOf(f.readAsStringSync());
      // Each part names its own topics, to tell which a change touched.
      if (RegExp(r'enum \w+Topic \{').hasMatch(code)) continue;
      final topics = {for (final m in _topicUse.allMatches(code)) m[2]!};
      expect(
        topics,
        isNot(contains('values')),
        reason: '$path follows every part of the settings',
      );
      if (topics.isNotEmpty) found[path] = topics;
    }
    expect(
      found,
      {for (final MapEntry(:key, :value) in _following.entries) key: value.$1},
      reason:
          'Follow the parts read, and list the file in _following with '
          'why.',
    );
  });

  test('what a background backup notes is followed by nothing that plans '
      'the reminders or writes the widget', () {
    for (final path in [
      'lib/src/features/reminders/model/reminder_alerts.dart',
      'lib/src/features/overview/model/home_widget.dart',
      'lib/src/app/app.dart',
    ]) {
      final (topics, _) = _following[path]!;
      expect(topics, isNot(contains('driveBackup')), reason: path);
      expect(topics, isNot(contains('phoneBackup')), reason: path);
    }
  });
}

/// The topics of each part of the saved choices.
final _topicUse = RegExp(
  r'\b(PreferenceTopic|LockTopic|ReminderTopic|BackupTopic|OverviewTopic|'
  r'UpdateTopic|HoldingNamesTopic|AccountTopic)\.(\w+)',
);

/// Who follows which parts of the settings, and why.
const _following = <String, (Set<String>, String)>{
  'lib/src/app/app.dart': (
    {'look'},
    'The colours and the taps felt, applied to the whole app.',
  ),
  'lib/src/app/about_section.dart': ({'updates'}, '自動檢查新版本.'),
  'lib/src/app/backup_nudge.dart': (
    {'backupNudge', 'phoneBackup', 'driveBackup'},
    '總覽\'s reminder: closed, or gone once a way of backing up is on.',
  ),
  'lib/src/app/recap_row.dart': (
    {'recap'},
    "The last month's 回顧 on 首頁: put away until the next month's.",
  ),
  'lib/src/app/start_steps.dart': (
    {'startSteps'},
    '總覽\'s first steps on a new book: closed for good.',
  ),
  'lib/src/app/ledger_investments.dart': (
    {'names'},
    '投資: the short names given to stocks, shown on their cards.',
  ),
  'lib/src/app/saved_choices.dart': (
    {'phoneBackup', 'driveBackup', 'updates'},
    'What the background jobs are handed: Drive, the folder, the look '
        'for a newer version.',
  ),
  'lib/src/app/settings_page.dart': (
    {'look', 'reminders', 'phoneBackup', 'driveBackup', 'homeWidget'},
    'The index cards say the look, the reminders on and the backups; '
        '外觀與操作 says the widget.',
  ),
  'lib/src/features/accounts/ui/net_worth_page.dart': (
    {'milestones'},
    '淨資產: how far apart its milestones are, set on the page itself.',
  ),
  'lib/src/features/backup/ui/backup_section.dart': (
    {'phoneBackup', 'driveBackup'},
    'The folder and Drive cards.',
  ),
  'lib/src/features/lock/ui/security_section.dart': ({'lock'}, '自動上鎖.'),
  'lib/src/features/overview/model/home_widget.dart': (
    {'homeWidget'},
    'The figures the widget shows, its one setting.',
  ),
  'lib/src/features/overview/ui/overview.dart': ({'overview'}, "總覽's blocks."),
  'lib/src/features/overview/ui/sections/start_section.dart': (
    {'startCard'},
    '開始使用 on a new book: closed for good.',
  ),
  'lib/src/features/reminders/model/reminder_alerts.dart': (
    {'reminders'},
    'The plan of reminders: what is on, and when.',
  ),
  'lib/src/features/reminders/ui/reminders_section.dart': (
    {'reminders'},
    'The nudge time panel.',
  ),
  'lib/src/features/overview/forms/overview_cards.dart': (
    {'homeWidget'},
    'The widget panel.',
  ),
  'lib/src/features/settings/ui/preferences_section.dart': (
    {'look'},
    'The look panel.',
  ),
};
