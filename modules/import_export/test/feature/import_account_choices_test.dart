import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/feature/import_looks.dart';
import 'package:ledger_import_export/calc/import.dart';
import 'package:ledger_import_export/feature/import_account_choices.dart';
import 'package:ledger_import_export/feature/import_page.dart';
import 'package:ledger_import_export/model/words.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

// COR-01: a file of names alone naming two accounts of one name asks
// which, and imports nothing till then.

void main() {
  testWidgets('a name of two accounts is asked about, then read as chosen, '
      'and may be chosen again', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, Object?>{
              'text':
                  '日期,類型,金額,帳戶,分類\n'
                  '2026-10-01,支出,300,現金,飲食日常\n'
                  '2026-10-02,支出,500,現金,飲食日常\n',
            }
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final book = FakeBook(
      accounts: [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('w2', '現金', AccountKind.cash, 0),
        Account('w3', '現金', AccountKind.cash, 0, archived: true),
      ],
    );
    final reads = FakeReads(book);
    final looks = FakeLooks();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => importInto(
                context,
                ImportExportBook(reads, FakeView(), looks.looks),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('open');
    await tap('貼上');
    expect(find.text(importAccountQuestionWords('現金', 2, 3)), findsOneWidget);
    expect(find.text(importUntypedWaitingWords(2)), findsOneWidget);
    // Nothing imported before the answer.
    expect(find.text(importAccountFirstWords), findsOneWidget);
    await tap(importAccountFirstWords);
    expect(book.entries, isEmpty);
    final second = importAccountChoiceWords(
      '現金',
      homeCode,
      archived: false,
      place: 2,
    );
    expect(
      find.text(
        importAccountChoiceWords('現金', homeCode, archived: false, place: 1),
      ),
      findsOneWidget,
    );
    expect(
      find.text(importAccountChoiceWords('現金', homeCode, archived: true)),
      findsOneWidget,
    );
    await tap(second);
    expect(find.text(importAccountQuestionWords('現金', 2, 3)), findsNothing);
    expect(find.text(importAccountChosenWords('現金', second)), findsOneWidget);
    expect(find.text('匯入 2 筆'), findsOneWidget);
    await tap(importAccountAgainWords);
    expect(find.text(importAccountQuestionWords('現金', 2, 3)), findsOneWidget);
    await tap(second);
    await tap('匯入 2 筆');
    expect([for (final e in book.entries) e.account], ['w2', 'w2']);
  });

  testWidgets('review 118, R118-5: questions not enabled take no answer', (
    tester,
  ) async {
    const key = (name: '現金', currency: null, fileId: null, place: null);
    final accounts = [
      Account('w1', '現金', AccountKind.cash, 0),
      Account('w2', '現金', AccountKind.cash, 0),
    ];
    final told = <(AccountKey, String?)>[];
    Future<void> show({required bool enabled}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportAccountChoices(
            asking: [(key: key, among: accounts, lines: 2)],
            chosen: const {},
            accounts: accounts,
            enabled: enabled,
            onChoose: (key, id) => told.add((key, id)),
          ),
        ),
      ),
    );
    final first = importAccountChoiceWords(
      '現金',
      homeCode,
      archived: false,
      place: 1,
    );
    // Shown while another file is read: the last file's, not to answer.
    await show(enabled: false);
    await tester.tap(find.text(first), warnIfMissed: false);
    expect(told, isEmpty);
    await show(enabled: true);
    await tester.tap(find.text(first));
    await tester.tap(find.text(importAccountAddWords('現金')));
    expect(told, [(key, 'w1'), (key, addAccountAnswer)]);
  });

  testWidgets('review 118, R118-2: an account of the name may be added', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? <String, Object?>{
              'text':
                  '日期,類型,金額,帳戶,分類\n'
                  '2026-10-01,支出,300,現金,飲食日常\n',
            }
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final book = FakeBook(
      accounts: [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('w2', '現金', AccountKind.cash, 0),
      ],
    );
    final looks = FakeLooks();
    final reads = FakeReads(book);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => importInto(
                context,
                ImportExportBook(reads, FakeView(), looks.looks),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('open');
    await tap('貼上');
    await tap(importAccountAddWords('現金'));
    expect(
      find.text(importAccountChosenWords('現金', importAccountAddWords('現金'))),
      findsOneWidget,
    );
    await tap('匯入 1 筆');
    expect(reads.added, ['現金']);
    expect(book.entries.single.account, isNot(anyOf('w1', 'w2')));
  });
}
