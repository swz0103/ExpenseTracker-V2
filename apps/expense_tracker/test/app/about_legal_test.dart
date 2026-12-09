// SEC-01, DOC-07, SEC-02: 關於 has the app's license with the third-party
// ones, and what the app does with data, in the app itself.
import 'package:expense_tracker/src/app/about_section.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/platform_services.dart';
import 'package:expense_tracker/src/core/messages/legal_messages.dart';
import 'package:expense_tracker/src/features/backup/model/backup_keeping.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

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

  testWidgets('開源授權 opens the license page with the GPL notice', (
    tester,
  ) async {
    await open(tester);
    await go(tester, [LicenseWords.title]);
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text(LicenseWords.legalese), findsOneWidget);
  });

  testWidgets('資料與隱私 says where data goes and links the full policy', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await open(tester);
    await go(tester, [PrivacyWords.title]);
    await tester.pumpAndSettle();
    for (final (heading, lines) in PrivacyWords.sections) {
      expect(find.text(heading), findsOneWidget);
      for (final line in lines) {
        expect(find.text(line), findsOneWidget);
      }
    }
    expect(find.text(PrivacyWords.policyUrl), findsOneWidget);
    await go(tester, [PrivacyWords.copyLink]);
    await tester.pump();
    expect(copied, PrivacyWords.policyUrl);
  });

  test('the in-app summary names what the policy names', () {
    final lines = [
      for (final (heading, lines) in PrivacyWords.sections) ...[
        heading,
        ...lines,
      ],
    ].join('\n');
    // The data flows docs/privacy.md lists, each in the summary too.
    for (final word in [
      '證交所',
      '櫃買中心',
      '臺灣銀行',
      'GitHub',
      '雲端硬碟',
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

  test('MED-1 (review 120): the summary says a code is sent on its own '
      'when its close is missing, not only from its chart', () {
    final market = PrivacyWords.sections
        .expand((s) => s.$2)
        .firstWhere((l) => l.startsWith('收盤價與匯率'));
    expect(market, contains('抓不到收盤價'));
    expect(market, contains('代號'));
    expect(market, contains('有外幣帳戶時'));
  });

  group('HIGH-2 (review 120): how many backups stay', () {
    const days = BackupKeeping.days;
    const weeks = BackupKeeping.weeks;
    const months = BackupKeeping.months;
    final privacy = File('../../docs/privacy.md').readAsStringSync();

    test('docs/privacy.md says what BackupKeeping keeps', () {
      expect(privacy, contains('最近 $days 天、最近 $weeks 週、最近 $months 個月各最新一份'));
      expect(privacy, contains('最多約 ${days + weeks + months} 份'));
      expect(privacy, contains('最久約 $months 個月'));
    });

    test('no document still says only the newest five stay', () {
      final docs = [
        File('../../README.md'),
        ...Directory('../../docs')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.md'))
            .where((f) => !f.path.endsWith('CHANGELOG.md')),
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
