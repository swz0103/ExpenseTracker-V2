import 'dart:io';

import 'package:expense_tracker/src/app/demo/preview_services.dart';
import 'package:expense_tracker/src/app/platform_services.dart';
import 'package:expense_tracker/src/app/settings_page.dart';
import 'package:expense_tracker/src/app/settings_search.dart';
import 'package:design/findable.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/setting_topic.dart';
import 'package:expense_tracker/src/core/messages/reminder_messages.dart';
import 'package:expense_tracker/src/core/messages/update_messages.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/backup/model/drive_sync.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_section.dart';
import 'package:expense_tracker/src/features/reminders/model/calendar_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_calendar.dart';
import '../support/fake_drive.dart';
import '../support/fake_folder.dart';
import '../support/places.dart';
import '../support/review_book.dart';

/// Every setting declares the words search finds it by, beside the
/// card that shows it, and search lists every setting so declared. A card,
/// switch, row or button on a settings page outside a [Findable] is a
/// setting search cannot find; a [Findable] whose topic its page does not
/// list ([topicsOn]) is one search never offers.
void main() {
  setUpAll(loadFonts);

  /// What a person can press or type into: each must be in a [Findable].
  bool control(Widget w) =>
      (w is InkResponse && w.onTap != null) ||
      w is TickSwitch ||
      w is TextField ||
      (w is GestureDetector && w.onTap != null);

  /// The controls of the page shown that are in no [Findable], each by
  /// what it says; the topics of those built.
  (List<String>, Set<SettingTopic>) look(WidgetTester tester) {
    final loose = <String>[];
    final page = find.byType(FindScope);
    final header = find.descendant(
      of: page,
      matching: find.byType(CenterHeader),
    );
    final inHeader = {
      for (final e
          in find
              .descendant(of: header, matching: find.byWidgetPredicate(control))
              .evaluate())
        e,
    };
    for (final e
        in find
            .descendant(of: page, matching: find.byWidgetPredicate(control))
            .evaluate()) {
      if (inHeader.contains(e)) continue;
      if (e.findAncestorWidgetOfExactType<Findable>() != null) continue;
      final words = [
        for (final t
            in find
                .descendant(
                  of: find.byElementPredicate((x) => x == e),
                  matching: find.byType(Text),
                )
                .evaluate())
          (t.widget as Text).data ?? '',
      ].join(' ');
      loose.add('${e.widget.runtimeType} $words');
    }
    final built = {
      for (final e
          in find
              .descendant(of: page, matching: find.byType(Findable))
              .evaluate())
        (e.widget as Findable).topic,
    };
    return (loose, built);
  }

  /// Declared on a page but not built in these tests, and why.
  final notBuiltHere = <SettingTopic, String>{
    AboutTopics.updates: 'only where the app can update itself (sideload)',
    AboutTopics.opening: 'only where the app can update itself (sideload)',
    AboutTopics.sampleReset: 'only in the web preview',
    ReminderTopics.phone: 'once the phone has said how it stands',
  };

  /// What [page] offers search with the services the settings were
  /// opened with.
  List<SettingTopic> offered(WidgetTester tester, SettingsDestination page) =>
      offeredOn(
        page,
        tester.widget<SettingsPage>(find.byType(SettingsPage)).services,
      );

  void check(
    WidgetTester tester,
    SettingsDestination page,
    List<SettingTopic> offered,
  ) {
    final (loose, topics) = look(tester);
    expect(loose, isEmpty, reason: '${page.label}: not found by search');
    for (final topic in topics) {
      expect(
        topicsOn(page),
        contains(topic),
        reason: '${topic.name} is not in ${page.label}\'s topics',
      );
    }
    // Search offers what the page then shows, no more.
    expect(
      [
        for (final topic in offered)
          if (!topics.contains(topic)) topic.name,
      ],
      isEmpty,
      reason: '${page.label}: offered by search but not built',
    );
    expect(
      [
        for (final topic in topics)
          if (!offered.contains(topic)) topic.name,
      ],
      isEmpty,
      reason: '${page.label}: built but not offered by search',
    );
  }

  // The words each card on the settings' first page goes by.
  const paths = {
    SettingsDestination.importExport: '匯入與匯出',
    SettingsDestination.about: '關於',
    SettingsDestination.appearance: '外觀與操作',
    SettingsDestination.trash: '最近刪除',
    SettingsDestination.backup: '沒有自動備份',
  };

  /// 備份與還原 with Google Drive and a folder, shown alone; what search
  /// offers on it.
  Future<List<SettingTopic>> backupWithBoth(WidgetTester tester) async {
    final preferences = BackupSettings();
    Future<void> withBackup(
      Future<void> Function(File) use, {
      bool withPhotos = true,
    }) async {}
    DriveSync drive() => DriveSync(
      DriveBackup(
        FakeDrive(),
        token: ({required interactive}) async => 'token',
        forget: (_) async {},
      ),
      preferences,
      withBackup: withBackup,
      revision: () => 1,
      ledger: 'L1',
    );
    PhoneBackup phone() => PhoneBackup(
      FakeFolder(),
      preferences,
      withBackup: withBackup,
      revision: () => 1,
      ledger: 'L1',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: FindScope(
            sought: null,
            child: SingleChildScrollView(
              child: BackupSection(
                backupManager: DemoBackupManager(),
                drive: drive(),
                phone: phone(),
                preferences: preferences,
              ),
            ),
          ),
        ),
      ),
    );
    return offeredOn(
      SettingsDestination.backup,
      PlatformServices(
        backupManager: DemoBackupManager(),
        drive: drive(),
        phone: phone(),
      ),
    );
  }

  /// Every way a page is shown here: its name, the page, and how it is
  /// opened, answering what search offers on it.
  final ways =
      <
        (
          String,
          SettingsDestination,
          Future<List<SettingTopic>> Function(WidgetTester),
        )
      >[
        for (final MapEntry(key: page, value: card) in paths.entries)
          (
            '${page.label}: every setting is found by search',
            page,
            (tester) async {
              await show(tester, 400, 1);
              await go(tester, ['更多', '設定', card]);
              return offered(tester, page);
            },
          ),
        (
          '券商手續費, from the top of 投資: every setting is found by search',
          SettingsDestination.brokerFee,
          (tester) async {
            await show(tester, 400, 1);
            await go(tester, ['更多', '投資與股息']);
            await tester.tap(find.byTooltip('券商手續費'));
            await tester.pumpAndSettle();
            return offered(tester, SettingsDestination.brokerFee);
          },
        ),
        for (final page in [
          SettingsDestination.reminders,
          SettingsDestination.security,
        ])
          (
            '${page.label}, with a password, a fingerprint and a '
                'calendar: every setting is found by search',
            page,
            (tester) async {
              final dir = Directory.systemTemp.createTempSync(
                'settings-search-',
              );
              addTearDown(() => dir.deleteSync(recursive: true));
              await show(
                tester,
                400,
                1,
                book: reviewLedger(),
                keys: ReviewKeys(),
                calendar: CalendarSync(FakeCalendars(), dir),
              );
              await go(tester, ['更多', '設定', page.label]);
              return offered(tester, page);
            },
          ),
        for (final page in [
          SettingsDestination.reminders,
          SettingsDestination.security,
        ])
          (
            '${page.label}, with no password and no calendar: search '
                'offers only the settings shown',
            page,
            (tester) async {
              await show(tester, 400, 1);
              await go(tester, ['更多', '設定', page.label]);
              return offered(tester, page);
            },
          ),
        (
          '備份與還原 with Google Drive and a folder: every setting is '
              'found by search',
          SettingsDestination.backup,
          backupWithBoth,
        ),
      ];

  for (final (name, page, open) in ways) {
    testWidgets(name, (tester) async {
      check(tester, page, await open(tester));
    });
  }

  // Shows every way itself, so it holds when run alone or in any order.
  testWidgets('each page builds every setting it lists, but those it '
      'cannot show in a test', (tester) async {
    final built = <SettingsDestination, Set<SettingTopic>>{};
    for (final (_, page, open) in ways) {
      await open(tester);
      final (_, topics) = look(tester);
      (built[page] ??= {}).addAll(topics);
    }
    for (final page in SettingsDestination.values) {
      final missing = [
        for (final topic in topicsOn(page))
          if (!(built[page]?.contains(topic) ?? false) &&
              !notBuiltHere.containsKey(topic))
            topic.name,
      ];
      expect(missing, isEmpty, reason: '${page.label} lists but never built');
    }
  });

  test('no two settings share a name', () {
    final names = [for (final f in settingTopics) f.topic.name];
    expect(names.toSet().length, names.length, reason: '$names');
  });
}
