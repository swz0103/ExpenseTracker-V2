// 關於 has the app's license with the third-party
// ones, and what the app does with data, in the app itself.
import 'dart:io';

import 'package:expense_tracker/src/app/about_legal.dart';
import 'package:expense_tracker/src/app/about_licenses.dart';
import 'package:expense_tracker/src/app/about_privacy.dart';
import 'package:expense_tracker/src/app/about_section.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/platform_services.dart';
import 'package:expense_tracker/src/core/messages/legal_messages.dart';
import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// All that 資料與隱私 says, open or folded.
final _said = [
  PrivacyWords.gist,
  PrivacyWords.gistDetail,
  for (final (heading, items) in PrivacyWords.sections) ...[
    heading,
    for (final item in items) ...[item.title, item.gist, ...item.told],
  ],
];

void main() {
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              AboutSection(
                ledger: demoLedger(),
                services: const PlatformServices(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('開源授權 opens the page of licenses', (tester) async {
    await open(tester);
    await go(tester, [LicenseWords.title]);
    expect(find.byType(LicensesPage), findsOneWidget);
  });

  testWidgets('資料與隱私 opens the page of what the app does with data', (
    tester,
  ) async {
    await open(tester);
    await go(tester, [PrivacyWords.title]);
    expect(find.byType(PrivacyPage), findsOneWidget);
  });

  testWidgets('a line opens under itself, and folds again', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FoldRow(
            title: '收盤價與匯率',
            detail: '只帶股票代號、幣別',
            child: (_) => const Text('證交所'),
          ),
        ),
      ),
    );
    expect(find.text('證交所'), findsNothing);
    final row = find.bySemanticsLabel('收盤價與匯率，只帶股票代號、幣別');
    expect(
      tester.getSemantics(row),
      isSemantics(isButton: true, hasExpandedState: true, isExpanded: false),
    );
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('證交所'), findsOneWidget);
    expect(tester.getSemantics(row), isSemantics(isExpanded: true));
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('證交所'), findsNothing);
  });

  test('the in-app summary names what the policy names', () {
    final lines = _said.join('\n');
    // The data flows docs/privacy.md lists, each in the summary too.
    for (final word in [
      '證交所',
      '櫃買中心',
      'Frankfurter',
      '即匯站',
      '期交所',
      '財政部',
      'GitHub',
      '雲端硬碟',
      'Gmail',
      'Android 系統備份',
      '日曆',
      '卡名',
      '扣款帳戶',
      '診斷',
      '沒有廣告',
    ]) {
      expect(lines, contains(word));
    }
    expect(PrivacyWords.policyUrl, endsWith('docs/privacy.md'));
  });

  test('the rates of the moment are credited with their licence, where it '
      'is, and what was changed', () {
    final credit = PrivacyItem.prices.told.singleWhere(
      (line) => line.contains('即匯站'),
    );
    for (final word in [
      'tw.rter.info',
      'CC BY-SA 3.0 台灣',
      'creativecommons.org/licenses/by-sa/3.0/tw',
      '換算成新台幣',
    ]) {
      expect(credit, contains(word));
    }
  });

  test('the summary says a code is sent on its own '
      'when the lists lack its close, not only from its chart', () {
    final market = PrivacyItem.prices.told.join();
    expect(market, contains('清單還沒有當天的收盤價時，會帶著那幾檔的代號'));
    expect(market, contains('有外幣帳戶時'));
    // 匯率's own requests: only a currency's 走勢 says which one.
    expect(market, contains('點進某個幣別的走勢時，會帶著那個幣別'));
  });

  group('how many backups stay', () {
    const days = BackupKeeping.days;
    const weeks = BackupKeeping.weeks;
    const months = BackupKeeping.months;
    final privacy = File('../../docs/privacy.md').readAsStringSync();

    const perLine = days + weeks + months;

    test('docs/privacy.md says what BackupKeeping keeps', () {
      expect(
        privacy,
        contains('**有備份的**最近 $days 天、最近 $weeks 週、最近 $months 個月各最新一份'),
      );
      expect(privacy, contains('每段歷史最多約 $perLine 份'));
      // Each lineage on its own;
      // those without one, and those unread, never let go.
      expect(privacy, contains('每段歷史各自照上面保留'));
      expect(privacy, contains('最新的一份一定留下'));
      expect(privacy, contains('沒有記歷史的備份，與這次讀不出內容的備份，App 都不刪'));
      expect(privacy, contains('每還原一次多一段歷史，約多 $perLine 份'));
      expect(privacy, isNot(contains('到第 8 段為止')));
      // The app's own backups keep a few lineages only: they can be
      // removed no other way than by uninstalling.
      const own = BackupKeeping.ownLineages;
      expect(privacy, contains('App 自己的備份最多 $own 段歷史'));
      expect(privacy, contains('最多約 ${own * perLine} 份'));
      expect(privacy, isNot(contains('App 自己的備份越多，沒有上限')));
    });

    test('what the policy names is what BackupKeeping keeps, '
        'however many restores and phones', () {
      final now = DateTime(2026, 12, 9, 12);
      final backups = <KeptBackup<int>>[];
      var revision = 0;
      // Twelve lineages, an older-version line and an unread line, each
      // with two years of daily backups.
      const lineages = 12;
      for (final lineage in [
        for (var l = 0; l < lineages; l++) 'L$l',
        null,
        'unread',
      ]) {
        for (var d = 0; d < 730; d++) {
          backups.add((
            item: backups.length,
            revision: lineage == 'unread' ? null : ++revision,
            at: now.subtract(Duration(days: d, minutes: backups.length)),
            lineage: lineage == 'unread' ? null : lineage,
          ));
        }
      }
      final gone = BackupKeeping.beyond(backups).toSet();
      final kept = backups.length - gone.length;
      // The two without a lineage all stay; each lineage at most its 17.
      expect(kept, lessThanOrEqualTo(lineages * perLine + 2 * 730));
      expect(kept, greaterThan(lineages * 7 + 2 * 730));
      // A book with one history keeps no more than one line's worth.
      final one = backups.where((b) => b.lineage == 'L0').toList();
      expect(
        one.length - BackupKeeping.beyond(one).length,
        lessThanOrEqualTo(perLine),
      );
    });

    test('no document promises a time limit '
        'BackupKeeping does not keep', () {
      // A backup is made only when the book changed, and the days, weeks
      // and months counted are those with a backup: a book changed once a
      // quarter keeps backups from long before $months months ago.
      final now = DateTime(2026, 12, 9);
      final backups = [
        for (var i = 0; i < 12; i++)
          (
            item: i,
            revision: 100 - i,
            at: now.subtract(Duration(days: 90 * i)),
            lineage: 'L',
          ),
      ];
      final gone = BackupKeeping.beyond(backups).toSet();
      final oldestKept = backups.lastWhere((b) => !gone.contains(b.item)).at;
      expect(
        now.difference(oldestKept).inDays,
        greaterThan(months * 31),
        reason: 'BackupKeeping now keeps a time limit: say so in the docs',
      );
      // So the policy says so, and nothing says a backup lasts at most so
      // long.
      expect(privacy, contains('留下的最舊一份可能早於 $months 個月前'));
      final limit = RegExp(
        r'最久(約)?\s*\d+\s*(天|週|個月|年)|'
        r'(只|最多)(保留|留)\s*\d+\s*(天|週|個月|年)|'
        r'超過\s*\d+\s*(天|週|個月|年)的備份',
      );
      final texts = {
        'docs/privacy.md': privacy,
        for (final file in [
          File('../../docs/architecture.md'),
          ...Directory('../../docs/architecture')
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.md')),
        ])
          file.path.replaceFirst('../../', ''): file.readAsStringSync(),
        'README.md': File('../../README.md').readAsStringSync(),
        'PrivacyWords': _said.join('\n'),
      };
      for (final MapEntry(key: name, value: text) in texts.entries) {
        for (final line in text.split('\n')) {
          if (!line.contains('備份')) continue;
          expect(line, isNot(matches(limit)), reason: name);
        }
      }
    });

    test('no document still says only the newest five stay', () {
      final docs = [
        File('../../README.md'),
        ...Directory('../../docs')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.md'))
            .where((f) => !f.path.toLowerCase().contains('changelog')),
      ];
      for (final file in docs) {
        for (final line in file.readAsLinesSync()) {
          if (!line.contains('5 份')) continue;
          expect(
            line,
            contains('後來改為'),
            reason: '${file.path} still says five backups stay',
          );
        }
      }
    });
  });
}
