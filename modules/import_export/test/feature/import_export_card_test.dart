import 'package:design/components/setting_card.dart' show AcrossCard;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/feature/import_export_card.dart';
import 'package:ledger_import_export/src/feature/import_export_module.dart';
import 'package:shell/points.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

Entry _spent(String id, DateTime day) => Entry(
  id: id,
  date: day,
  type: EntryType.expense,
  amount: 100,
  account: 'cash',
  category: '飲食日常',
);

Future<void> tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  late FakeBook book;
  late FakeLooks looks;
  late FakeFiles? files;

  setUp(() {
    // Today is 2026-10-15: two this month, one earlier this year, one last.
    book = FakeBook(
      entries: [
        _spent('a', DateTime.utc(2025, 12, 31)),
        _spent('b', DateTime.utc(2026, 3, 1)),
        _spent('c', DateTime.utc(2026, 10, 1)),
        _spent('d', DateTime.utc(2026, 10, 14)),
      ],
    );
    looks = FakeLooks();
    files = FakeFiles();
  });

  Future<void> open(WidgetTester tester) async {
    final contributions = Contributions();
    ImportExportModule.install(
      contributions,
      const ModuleHost(),
      reads: (view) => FakeReads(book, files: files),
      looks: looks.looks,
    );
    final item = contributions.of(ShellPoints.settings).single;
    expect(item.page, ImportExportSettings.page);
    expect(item.topics, ImportExportSection.topics);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              Builder(
                builder: (context) => item.build(
                  context,
                  PageContext(
                    book: FakeView(),
                    edits: _NoEdits(),
                    nav: _NoNav(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('CSV 檔案'), findsOneWidget);
    expect(find.text('電子發票'), findsOneWidget);
    // It reads files and pasted lines; it scans nothing (UX-05).
    expect(find.text('貼上載具或財政部 CSV'), findsOneWidget);
    expect(find.textContaining('掃'), findsNothing);
    await tap(tester, '匯出 CSV');
    expect(find.text('匯出多少'), findsOneWidget);
  }

  testWidgets('this month, saved under its month', (tester) async {
    await open(tester);
    await tap(tester, '匯出 2 筆');
    expect(files!.saved.single.$1, 'Extra記帳-2026-10.csv');
    expect(files!.saved.single.$2.trim().split('\n'), hasLength(3));
    expect(find.text('已下載 2 筆紀錄的 CSV'), findsOneWidget);
  });

  testWidgets('this year, everything, and from one day to another', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('1–10 月'), findsOneWidget);
    expect(find.text('4 筆'), findsOneWidget);
    await tap(tester, '今年');
    await tap(tester, '匯出 3 筆');
    expect(files!.saved.last.$1, 'Extra記帳-2026.csv');
    await tap(tester, '匯出 CSV');
    await tap(tester, '全部');
    await tap(tester, '匯出 4 筆');
    expect(files!.saved.last.$1, 'Extra記帳-全部.csv');
    await tap(tester, '匯出 CSV');
    await tap(tester, '自訂');
    // Left unchosen, the days stay.
    await tap(tester, '從');
    expect(looks.log.last, 'date 從哪天');
    // A first day after the last moves the last with it, and back.
    looks.day = DateTime.utc(2026, 10, 15);
    await tap(tester, '從');
    expect(find.text('匯出 0 筆'), findsOneWidget);
    await tap(tester, '匯出 0 筆');
    expect(find.text('匯出多少'), findsOneWidget);
    looks.day = DateTime.utc(2026, 3, 1);
    await tap(tester, '到');
    expect(looks.log.last, 'date 到哪天');
    await tap(tester, '匯出 1 筆');
    expect(files!.saved.last.$1, 'Extra記帳-20260301-20260301.csv');
  });

  testWidgets('without files, an export is copied', (tester) async {
    files = null;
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
    await open(tester);
    await tap(tester, '匯出 2 筆');
    expect(copied!.trim().split('\n'), hasLength(3));
    expect(find.text('已複製 2 筆紀錄的 CSV'), findsOneWidget);
  });

  testWidgets('review 100, R100-4: without files, the copy is made in the '
      'tap itself, as a browser asks; one refused says so', (tester) async {
    files = null;
    // A clipboard that, as a browser's, refuses a copy made once the
    // person's gesture is over.
    var inGesture = false;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          if (!inGesture) {
            throw PlatformException(code: 'copy_fail');
          }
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
    await open(tester);
    inGesture = true;
    await tester.tap(find.text('匯出 2 筆'));
    inGesture = false;
    await tester.pumpAndSettle();
    expect(copied!.trim().split('\n'), hasLength(3));
    expect(find.text('已複製 2 筆紀錄的 CSV'), findsOneWidget);
    // Refused: said, and recorded as a copy.
    await open(tester);
    await tap(tester, '匯出 2 筆');
    expect(find.textContaining('複製失敗：'), findsOneWidget);
    expect(looks.log, contains('record 複製匯出檔'));
  });

  testWidgets('a save cancelled says nothing; one that fails says so', (
    tester,
  ) async {
    files = FakeFiles(cancel: true);
    await open(tester);
    await tap(tester, '匯出 2 筆');
    expect(find.textContaining('已下載'), findsNothing);
    files = FakeFiles(saveError: const FormatException('disk full'));
    await open(tester);
    await tap(tester, '匯出 2 筆');
    expect(find.textContaining('匯出失敗：'), findsOneWidget);
    expect(looks.log, contains('record 下載匯出檔'));
  });

  testWidgets('review 91, R91-1: a write apart that fails, the sheet '
      'closed, says so and is recorded', (tester) async {
    looks.writeError = StateError('匯出檔沒有寫成');
    await open(tester);
    await tap(tester, '匯出 2 筆');
    expect(find.textContaining('匯出失敗：'), findsOneWidget);
    expect(looks.log, contains('record 下載匯出檔'));
  });

  testWidgets('匯入 opens the import of a CSV file and of e-invoices', (
    tester,
  ) async {
    await open(tester);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await tap(tester, 'CSV 檔案');
    expect(find.text('匯入 CSV'), findsOneWidget);
    expect(find.widgetWithText(AcrossCard, '選檔案'), findsOneWidget);
    Navigator.of(tester.element(find.text('匯入 CSV'))).pop();
    await tester.pumpAndSettle();
    await tap(tester, '電子發票');
    expect(find.text('匯入電子發票'), findsOneWidget);
  });
}

final class _NoEdits implements BookEdits {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _NoNav implements ShellNav {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
