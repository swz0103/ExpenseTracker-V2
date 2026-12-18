import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/feature/import_looks.dart';
import 'package:ledger_import_export/src/feature/import_page.dart';
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

// Review 125: what a question about an account found by its id, or by
// the lines the book holds, says (R125-1, R125-7), and an answer to add
// one said as what it does, whatever is answered before or after
// (R125-4).

/// The clipboard holding [text] when pasted.
void _clipboard(WidgetTester tester, String text) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => call.method == 'Clipboard.getData'
        ? <String, Object?>{'text': text}
        : null,
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

/// The import page opened on [reads], [text] pasted; then the function
/// given back taps a text (the last of it) and settles.
Future<Future<void> Function(String text)> _pasted(
  WidgetTester tester,
  FakeReads reads,
  String text,
) async {
  _clipboard(tester, text);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => importInto(
              context,
              ImportExportBook(reads, FakeView(), FakeLooks().looks),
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
  await tap(ImportPageWords.paste);
  return tap;
}

const _example = (day: '2026-10-01', amount: '300', what: '飲食日常');

String _offered(String name, {bool archived = false}) =>
    importAccountChoiceWords(
      name,
      homeCode,
      archived: archived,
      about: importAccountLatestWords(null),
    );

void main() {
  group('an account found by its id, archived since: asked, said so', () {
    const text =
        '日期,類型,金額,帳戶,分類,帳戶編號\n'
        '2026-10-01,支出,300,現金,飲食日常,w1\n';

    testWidgets('of the name', (tester) async {
      final book = FakeBook(
        accounts: [Account('w1', '現金', AccountKind.cash, 0, archived: true)],
      );
      final tap = await _pasted(tester, FakeReads(book), text);
      final question = importAccountQuestionWords(
        '現金',
        1,
        1,
        examples: [_example],
        archived: true,
      );
      expect(
        question,
        '檔案裡的「現金」（1 行，例如 2026-10-01 300 飲食日常）'
        '的帳戶編號對到帳本的「現金」（已封存），要記到哪一個？（它列第一）',
      );
      expect(find.text(question), findsOneWidget);
      await tap(_offered('現金', archived: true));
      await tap('匯入 1 筆');
      expect(book.entries.single.account, 'w1');
    });

    testWidgets('renamed too', (tester) async {
      final book = FakeBook(
        accounts: [Account('w1', '老公現金', AccountKind.cash, 0, archived: true)],
      );
      await _pasted(tester, FakeReads(book), text);
      final question = importAccountQuestionWords(
        '現金',
        1,
        1,
        examples: [_example],
        renamed: '老公現金',
        archived: true,
      );
      expect(
        question,
        '檔案裡的「現金」（1 行，例如 2026-10-01 300 飲食日常）'
        '的帳戶編號對到帳本的「老公現金」（已封存、名稱不同），要記到哪一個？（它列第一）',
      );
      expect(find.text(question), findsOneWidget);
      expect(find.textContaining('同一個帳戶'), findsNothing);
    });
  });

  testWidgets('R125-1: booked before in the book\'s 現金, renamed since: '
      'asked, by where the lines were booked', (tester) async {
    final book = FakeBook(
      accounts: [Account('mine', '老公現金', AccountKind.cash, 0)],
      entries: [
        Entry(
          id: 'f1',
          date: DateTime.utc(2026, 10, 1),
          type: EntryType.expense,
          amount: 30000,
          account: 'mine',
          category: '飲食日常',
        ),
      ],
    );
    final tap = await _pasted(
      tester,
      FakeReads(book),
      '日期,類型,金額,帳戶,分類,編號,帳戶編號\n'
      '2026-10-01,支出,300,現金,飲食日常,f1,w1\n'
      '2026-10-05,支出,500,現金,飲食日常,f2,w1\n',
    );
    expect(
      find.text(
        importAccountQuestionWords(
          '現金',
          1,
          1,
          examples: [(day: '2026-10-05', amount: '500', what: '飲食日常')],
          renamed: '老公現金',
          learned: true,
        ),
      ),
      findsOneWidget,
    );
    // 老公現金, told by its latest entry.
    final offered = find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').startsWith('老公現金・'),
    );
    expect(offered, findsOneWidget);
    await tester.tap(offered);
    await tester.pumpAndSettle();
    await tap('匯入 1 筆');
    expect([for (final e in book.entries) e.account], ['mine', 'mine']);
  });

  group('R125-4: to add one adds one, whatever is answered after', () {
    // The file's id is of no id's shape: the account added for it is made
    // anew each read; a line by hand of its name.
    const text =
        '日期,類型,金額,帳戶,分類,帳戶編號\n'
        '2026-10-01,支出,300,現金,飲食日常,a:b\n'
        '2026-10-02,支出,500,現金,飲食日常,\n';
    FakeBook book() => FakeBook(
      accounts: [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('w2', '現金', AccountKind.cash, 0),
      ],
    );
    final add = importAccountAddWords('現金');
    final ofFile = importAccountChosenWords('現金', add, examples: [_example]);
    final ofHand = importAccountChosenWords('現金', add);

    testWidgets('the line by hand first, then the file\'s', (tester) async {
      final ledger = book();
      final reads = FakeReads(ledger);
      final tap = await _pasted(tester, reads, text);
      expect(find.text(add), findsNWidgets(2));
      await tap(add);
      expect(find.text(ofHand), findsOneWidget);
      await tap(add);
      expect(find.text(ofHand), findsOneWidget);
      expect(find.text(ofFile), findsOneWidget);
      expect(find.text(importAccountAddWords('現金', joins: true)), findsNothing);
      await tap('匯入 2 筆');
      expect(reads.added, ['現金', '現金']);
      expect({for (final e in ledger.entries) e.account}, hasLength(2));
    });

    testWidgets('the file\'s first, then to add one for the line by hand', (
      tester,
    ) async {
      final ledger = book();
      final reads = FakeReads(ledger);
      final tap = await _pasted(tester, reads, text);
      await tester.tap(find.text(add).first);
      await tester.pumpAndSettle();
      // Both offered: to put the line in the one added, or add one.
      expect(
        find.text(importAccountAddWords('現金', joins: true)),
        findsOneWidget,
      );
      await tap(add);
      expect(find.text(ofHand), findsOneWidget);
      expect(find.text(ofFile), findsOneWidget);
      await tap('匯入 2 筆');
      expect(reads.added, ['現金', '現金']);
      expect({for (final e in ledger.entries) e.account}, hasLength(2));
    });
  });

  testWidgets('R125-4: two lines by hand answered to add one: said so once '
      'read, one added', (tester) async {
    final ledger = FakeBook(
      accounts: [
        Account('a', '現金', AccountKind.cash, 0),
        Account('b', '現金', AccountKind.cash, 0),
      ],
    );
    final reads = FakeReads(ledger);
    final tap = await _pasted(
      tester,
      reads,
      '日期,類型,金額,帳戶,分類\n'
      '2026-10-03,支出,100,現金,飲食日常\n'
      '2026-10-04,支出,200,現金,飲食日常\n',
    );
    final add = importAccountAddWords('現金');
    await tap(add);
    expect(find.text(importAccountChosenWords('現金', add)), findsOneWidget);
    expect(
      find.text(
        importAccountChosenWords(
          '現金',
          importAccountAddWords('現金', joins: true),
        ),
      ),
      findsNothing,
    );
    await tap('匯入 2 筆');
    expect(reads.added, ['現金']);
    expect({for (final e in ledger.entries) e.account}, hasLength(1));
  });

  group('R129-3: the file\'s question chosen again, the line by hand\'s '
      'answer said as what it does', () {
    // w1 is the file's account, renamed since; a line by hand of the
    // file's name, the book's 現金 then one account of it.
    const text =
        '日期,類型,金額,帳戶,分類,編號,帳戶編號\n'
        '2026-10-05,支出,20,現金,飲食日常,f2,w1\n'
        '2026-10-06,支出,30,現金,飲食日常,,\n';
    FakeBook book() => FakeBook(
      accounts: [
        Account('w1', '老公現金', AccountKind.cash, 0),
        Account('a', '現金', AccountKind.cash, 0),
      ],
    );
    final add = importAccountAddWords('現金');
    final join = importAccountAddWords('現金', joins: true);

    /// The file's answered to add one, the line by hand's [answer]ed,
    /// then the file's chosen again as w1.
    Future<Future<void> Function(String)> chooseAgain(
      WidgetTester tester,
      FakeReads reads,
      String answer,
    ) async {
      final tap = await _pasted(tester, reads, text);
      await tap(add);
      expect(find.text(join), findsOneWidget);
      await tap(answer);
      expect(find.text(importAccountChosenWords('現金', answer)), findsOneWidget);
      await tester.tap(find.text(importAccountAgainWords).first);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').startsWith('老公現金・'),
        ),
      );
      await tester.pumpAndSettle();
      return tap;
    }

    testWidgets('to add one: still said, one added', (tester) async {
      final ledger = book();
      final reads = FakeReads(ledger);
      final tap = await chooseAgain(tester, reads, add);
      expect(find.text(importAccountChosenWords('現金', add)), findsOneWidget);
      await tap('匯入 2 筆');
      expect(reads.added, ['現金']);
      final [file, hand] = [for (final e in ledger.entries) e.account];
      expect(file, 'w1');
      expect(hand, isNot(anyOf('w1', 'a')));
    });

    testWidgets('to put it in the one added, none added: no longer said, '
        'the line in the book\'s 現金', (tester) async {
      final ledger = book();
      final reads = FakeReads(ledger);
      final tap = await chooseAgain(tester, reads, join);
      expect(find.text(importAccountChosenWords('現金', join)), findsNothing);
      expect(find.textContaining(join), findsNothing);
      await tap('匯入 2 筆');
      expect(reads.added, isEmpty);
      expect([for (final e in ledger.entries) e.account], ['w1', 'a']);
    });
  });
}
