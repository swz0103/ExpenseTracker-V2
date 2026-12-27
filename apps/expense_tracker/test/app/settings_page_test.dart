import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/backup/model/backup_manager.dart';
import 'package:expense_tracker/src/app/platform_services.dart';
import 'package:expense_tracker/src/app/settings_page.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:design/design_system.dart' show TintedIcon;
import 'package:design/keys.dart';
import 'package:design/theme.dart' show AppColors;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:expense_tracker/src/app/demo/preview_services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// Saves files into a list instead of the phone's Downloads, or fails.
final class _SavingBackupManager implements BackupManager {
  _SavingBackupManager({this.fails = false});

  final bool fails;
  final saved = <(String, String)>[];

  @override
  Future<bool> exportFile(String name, String text) async {
    if (fails) throw StateError('disk full');
    saved.add((name, text));
    return true;
  }

  @override
  Future<({int count, int bytes})?> ownBackups() async => null;

  @override
  final BackupsChanged ownBackupsChanged = BackupsChanged();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late Ledger ledger;
  setUp(() => ledger = demoLedger());

  /// 匯入與匯出 of 設定, its cards the module's (ShellPoints.settings).
  Widget page({BackupManager? backups}) => MaterialApp(
    home: Scaffold(
      body: SettingsPage(
        ledger: ledger,
        nav: Nav(
          open: (_) {},
          back: () {},
          compose: ({type = EntryType.expense, entry, draft}) async {},
          showEntry: (_) {},
        ),
        services: PlatformServices(backupManager: backups),
        part: SettingsDestination.importExport,
      ),
    ),
  );

  Future<void> open(WidgetTester tester, {BackupManager? backups}) async {
    await tester.pumpWidget(page(backups: backups));
    await tester.pumpAndSettle();
    await go(tester, ['匯出 CSV']);
    expect(find.text('匯出多少'), findsOneWidget);
  }

  int monthCount() =>
      ledger.entries.inMonth(ledger.today.year, ledger.today.month).length;

  /// Presses 匯出 N 筆 and lets the save finish.
  Future<void> export(WidgetTester tester, int count) async {
    await go(tester, ['匯出 $count 筆']);
    await tester.pumpAndSettle();
  }

  testWidgets('this month is chosen first, and saved under its month', (
    tester,
  ) async {
    final backups = _SavingBackupManager();
    await open(tester, backups: backups);
    final count = monthCount();
    expect(count, greaterThan(0));
    await export(tester, count);

    final (name, text) = backups.saved.single;
    expect(name, 'Extra記帳-2026-10.csv');
    expect(text.trim().split('\n'), hasLength(count + 1));
    expect(find.text('已下載 $count 筆紀錄的 CSV'), findsOneWidget);
    expect(find.text('匯出多少'), findsNothing);
  });

  testWidgets('全部 and 今年 name the file for what they hold', (tester) async {
    final backups = _SavingBackupManager();
    await open(tester, backups: backups);
    await go(tester, ['全部']);
    await export(tester, ledger.entries.length);
    expect(backups.saved.last.$1, 'Extra記帳-全部.csv');

    await go(tester, ['匯出 CSV', '今年']);
    final year = [
      for (final e in ledger.entries.all)
        if (e.date.year == ledger.today.year) e,
    ];
    await export(tester, year.length);
    expect(backups.saved.last.$1, 'Extra記帳-2026.csv');
  });

  testWidgets('自訂 runs from the first of the month to today', (tester) async {
    final backups = _SavingBackupManager();
    await open(tester, backups: backups);
    await go(tester, ['自訂']);
    expect(find.text('從'), findsOneWidget);
    expect(find.text('到'), findsOneWidget);
    final count = [
      for (final e in ledger.entries.inMonth(2026, 10))
        if (!e.date.isAfter(ledger.today)) e,
    ].length;
    await export(tester, count);
    expect(backups.saved.single.$1, 'Extra記帳-20261001-20261004.csv');
  });

  // Run under TZ=Asia/Taipei and TZ=America/New_York by CI as well: a
  // picked day is a UTC midnight, and comparing it as an instant with a
  // local midnight dropped the first day east of UTC, the last one west.
  testWidgets('自訂 from a picked day takes that day and today whole', (
    tester,
  ) async {
    final backups = _SavingBackupManager();
    await open(tester, backups: backups);
    await go(tester, ['自訂', '從', '前天']);
    final picked = [
      for (final e in ledger.entries.all)
        if (e.date.year == 2026 && e.date.month == 10 && e.date.day >= 2) e,
    ];
    // The demo book's days: 2 entries on the 2nd, 2 on the 3rd, 10 on the
    // 4th (today): 2 + 2 + 10 = 14.
    expect(picked, hasLength(14));
    await export(tester, 14);
    final (name, text) = backups.saved.single;
    expect(name, 'Extra記帳-20261002-20261004.csv');
    // 14 rows under the heading row.
    expect(text.trim().split('\n'), hasLength(15));
  });

  for (final preview in [false, true]) {
    testWidgets('without a way to save files, the CSV is copied'
        '${preview ? ': the preview too (review 105, R105-4)' : ''}', (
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
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await open(tester, backups: preview ? DemoBackupManager() : null);
      final count = monthCount();
      await export(tester, count);
      expect(copied, isNotNull);
      expect(copied!.trim().split('\n'), hasLength(count + 1));
      expect(find.text('已複製 $count 筆紀錄的 CSV'), findsOneWidget);
    });
  }

  testWidgets('a save that fails says so', (tester) async {
    await open(tester, backups: _SavingBackupManager(fails: true));
    await export(tester, monthCount());
    // A StateError is nothing the person can act on: failureNote's words.
    expect(find.text('匯出失敗，可在診斷匯出詳細資料'), findsOneWidget);
  });

  testWidgets('匯入 offers a CSV file and e-invoices', (tester) async {
    await tester.pumpWidget(page());
    expect(find.text('CSV 檔案'), findsOneWidget);
    expect(find.text('電子發票'), findsOneWidget);
  });

  testWidgets('UX-06: a way of backing up not set says so in words, not '
      'with a bare !', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            ledger: ledger,
            nav: Nav(
              open: (_) {},
              back: () {},
              compose: ({type = EntryType.expense, entry, draft}) async {},
              showEntry: (_) {},
            ),
            services: PlatformServices(backupManager: DemoBackupManager()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('資料夾未設定'), findsOneWidget);
    expect(find.textContaining('!'), findsNothing);
  });

  group('the first page', () {
    /// Each card of [names]: where it is.
    Map<String, Rect> cards(WidgetTester tester) => {
      for (final page in SettingsDestination.values)
        // 備份與還原 is the main card, 券商手續費 opened from 投資.
        if (page != SettingsDestination.backup &&
            page != SettingsDestination.brokerFee)
          page.label: tester.getRect(find.byKey(Keys.tool(page.label))),
    };

    testWidgets('has six cards two to a row, each the icon on the left with '
        'the name and state at its right, all on one grey', (tester) async {
      await loadFonts();
      await show(tester, 360, 1);
      await go(tester, ['更多', '設定']);
      final at = cards(tester);
      expect(at, hasLength(6));
      final lefts = {for (final card in at.values) card.left};
      expect(lefts, hasLength(2));
      expect({for (final card in at.values) card.top}, hasLength(3));
      for (final MapEntry(key: name, value: rect) in at.entries) {
        final card = find.byKey(Keys.tool(name));
        final icon = tester.getRect(
          find.descendant(of: card, matching: find.byType(TintedIcon)),
        );
        final title = tester.getRect(
          find.descendant(of: card, matching: find.text(name)),
        );
        expect(icon.right, lessThan(title.left), reason: name);
        expect(icon.center.dy, closeTo(rect.center.dy, 1), reason: name);
        expect(rect.height, greaterThanOrEqualTo(48), reason: name);
        final ground = tester.widget<Material>(
          find.descendant(of: card, matching: find.byType(Material)).first,
        );
        expect(ground.color, AppColors.surface, reason: name);
      }
    });

    testWidgets('goes one card to a row where a name would shrink: large '
        'text on a small phone', (tester) async {
      await loadFonts();
      for (final (width, text) in [(320.0, 1.45), (360.0, 2.0)]) {
        await show(tester, width, text);
        await go(tester, ['更多', '設定']);
        expect(
          {for (final card in cards(tester).values) card.left},
          hasLength(1),
          reason: '$width at $text',
        );
      }
    });

    testWidgets('reads each card out once, its name and how it stands', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await show(tester, 360, 1);
      await go(tester, ['更多', '設定']);
      expect(find.bySemanticsLabel('安全，目前不用密碼'), findsOneWidget);
      expect(find.bySemanticsLabel('通知與提醒，都沒開'), findsOneWidget);
      expect(find.bySemanticsLabel('目前不用密碼'), findsNothing);
      handle.dispose();
    });

    testWidgets('says no automatic backup is on in full on a small phone at '
        '130%, not 沒有自…', (tester) async {
      await loadFonts();
      await show(tester, 320, 1.3);
      await go(tester, ['更多', '設定']);
      final words = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text('沒有自動備份'),
          matching: find.byType(RichText),
        ),
      );
      expect(words.didExceedMaxLines, isFalse);
      expect(words.size.width, greaterThan(0));
    });
  });
}
