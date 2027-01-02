import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:design/components/panels.dart' show PanelButton;
import 'package:design/components/setting_card.dart' show AcrossCard;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/import_file.dart';
import 'package:ledger_import_export/src/feature/import_account_choices.dart';
import 'package:ledger_import_export/src/feature/import_looks.dart';
import 'package:ledger_import_export/src/feature/import_page.dart';
import 'package:domain/data_exchange.dart' show TextEncoding, TextRead;
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

// A file of names alone naming two accounts of one name asks
// which, and imports nothing till then.

/// The clipboard holding what [text] says when pasted.
void _clipboard(WidgetTester tester, String Function() text) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => call.method == 'Clipboard.getData'
        ? <String, Object?>{'text': text()}
        : null,
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

/// The import page opened on [reads], its looks `looks`; then the
/// function given back taps a text and settles.
Future<Future<void> Function(String text)> _open(
  WidgetTester tester,
  FakeReads reads, [
  FakeLooks? looks,
]) async {
  final shown = looks ?? FakeLooks();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => importInto(
              context,
              ImportExportBook(reads, FakeView(), shown.looks),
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
  return tap;
}

const _twoLines =
    '日期,類型,金額,帳戶,分類\n'
    '2026-10-01,支出,300,現金,飲食日常\n'
    '2026-10-02,支出,500,現金,飲食日常\n';

const _examples = [
  (day: '2026-10-01', amount: '300', what: '飲食日常'),
  (day: '2026-10-02', amount: '500', what: '飲食日常'),
];

void main() {
  testWidgets('a name of two accounts is asked about, then read as chosen, '
      'and may be chosen again', (tester) async {
    _clipboard(tester, () => _twoLines);
    final book = FakeBook(
      accounts: [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('w2', '現金', AccountKind.cash, 0),
        Account('w3', '現金', AccountKind.cash, 0, archived: true),
      ],
    );
    final tap = await _open(tester, FakeReads(book));
    await tap('貼上');
    final question = importAccountQuestionWords(
      '現金',
      2,
      3,
      examples: _examples,
    );
    expect(find.text(question), findsOneWidget);
    expect(find.text(importUntypedWaitingWords(2)), findsOneWidget);
    // Nothing imported before the answer.
    expect(find.byType(PanelButton), findsNothing);
    String offered(int? place, {bool archived = false}) =>
        importAccountChoiceWords(
          '現金',
          homeCode,
          archived: archived,
          place: place,
          about: importAccountLatestWords(null),
        );
    expect(find.text(offered(1)), findsOneWidget);
    expect(find.text(offered(null, archived: true)), findsOneWidget);
    await tap(offered(2));
    final second = importAccountChoiceWords(
      '現金',
      homeCode,
      archived: false,
      place: 2,
    );
    expect(find.text(question), findsNothing);
    expect(find.text(importAccountChosenWords('現金', second)), findsOneWidget);
    expect(find.text('匯入 2 筆'), findsOneWidget);
    await tap(importAccountAgainWords);
    expect(find.text(question), findsOneWidget);
    await tap(offered(2));
    await tap('匯入 2 筆');
    expect([for (final e in book.entries) e.account], ['w2', 'w2']);
  });

  testWidgets('with amounts hidden, a line is told by its day and what it '
      'was for', (tester) async {
    const key = (name: '現金', currency: null, fileId: 'f');
    const line = (day: '2026-10-01', amount: '12,500', what: '早餐店');
    final accounts = [
      Account('w1', '現金', AccountKind.cash, 0),
      Account('w2', '現金', AccountKind.cash, 0),
    ];
    Future<void> show({required bool answered}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportAccountChoices(
            asking: [
              if (!answered)
                (
                  key: key,
                  among: accounts,
                  lines: 1,
                  examples: const [line],
                  several: false,
                  latest: const {'w1': line},
                  adding: const {},
                  renamed: null,
                  archived: false,
                  learned: false,
                  shared: false,
                  lost: false,
                  joins: false,
                ),
            ],
            chosen: {if (answered) key: 'w1'},
            examples: const {
              key: [line],
            },
            accounts: accounts,
            hidden: true,
            onChoose: (_, _) {},
          ),
        ),
      ),
    );
    for (final answered in [false, true]) {
      await show(answered: answered);
      expect(find.textContaining('12,500'), findsNothing);
      expect(find.textContaining('2026-10-01 早餐店'), findsWidgets);
    }
  });

  testWidgets('questions not enabled take no answer', (tester) async {
    const key = (name: '現金', currency: null, fileId: null);
    final accounts = [
      Account('w1', '現金', AccountKind.cash, 0),
      Account('w2', '現金', AccountKind.cash, 0),
    ];
    final told = <(AccountKey, String?)>[];
    Future<void> show({required bool enabled}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportAccountChoices(
            asking: [
              (
                key: key,
                among: accounts,
                lines: 2,
                examples: const [],
                several: false,
                latest: const {},
                adding: const {},
                renamed: null,
                archived: false,
                learned: false,
                shared: false,
                lost: false,
                joins: false,
              ),
            ],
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
      about: importAccountLatestWords(null),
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

  testWidgets('no other file is read while a file\'s '
      'questions are shown, so none of its answers meets another file', (
    tester,
  ) async {
    _clipboard(tester, () => _twoLines);
    final book = FakeBook(
      accounts: [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('w2', '現金', AccountKind.cash, 0),
      ],
    );
    final files = FakeFiles(read: const TextRead(_twoLines, TextEncoding.utf8));
    final tap = await _open(tester, FakeReads(book, files: files));
    expect(find.byType(AcrossCard), findsNWidgets(2));
    await tap(ImportPageWords.paste);
    final first = importAccountChoiceWords(
      '現金',
      homeCode,
      archived: false,
      place: 1,
      about: importAccountLatestWords(null),
    );
    expect(find.text(first), findsOneWidget);
    // 貼上 and 選檔案 are of the page before a file is read: with the
    // questions shown, the file they are of is the only one.
    expect(find.text(ImportPageWords.paste), findsNothing);
    // Only the step's name.
    expect(find.byType(AcrossCard), findsNothing);
    await tap(first);
    expect(find.text('匯入 2 筆'), findsOneWidget);
  });

  testWidgets('an account of the name may be added', (tester) async {
    _clipboard(
      tester,
      () =>
          '日期,類型,金額,帳戶,分類\n'
          '2026-10-01,支出,300,現金,飲食日常\n',
    );
    final book = FakeBook(
      accounts: [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('w2', '現金', AccountKind.cash, 0),
      ],
    );
    final reads = FakeReads(book);
    final tap = await _open(tester, reads);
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

  testWidgets('two of one name told apart by their '
      'lines, each account by its latest entry', (tester) async {
    final source = FakeBook(
      accounts: [
        Account('a', '現金', AccountKind.cash, 0),
        Account('b', '現金', AccountKind.cash, 0),
      ],
    );
    Entry spent(String id, int amount, String account, String note) => Entry(
      id: id,
      date: DateTime.utc(2026, 10, 3),
      type: EntryType.expense,
      amount: amount,
      account: account,
      note: note,
      category: '飲食日常',
    );
    _clipboard(
      tester,
      () => toCsv(source.account, [
        spent('f1', 300, 'a', '晚餐'),
        spent('f2', 500, 'b', '房租'),
      ]),
    );
    final book = FakeBook(
      accounts: [
        Account('v1', '現金', AccountKind.cash, 0),
        Account('v2', '現金', AccountKind.cash, 0),
      ],
      entries: [spent('old', 80, 'v2', '午餐')],
    );
    final tap = await _open(tester, FakeReads(book));
    await tap('貼上');
    final dinner = importAccountQuestionWords(
      '現金',
      1,
      2,
      several: true,
      examples: const [(day: '2026-10-03', amount: '300', what: '晚餐')],
    );
    expect(find.text(dinner), findsOneWidget);
    final v2 = importAccountChoiceWords(
      '現金',
      homeCode,
      archived: false,
      place: 2,
      about: '最近一筆 2026-10-03 80 午餐',
    );
    expect(find.text(v2), findsNWidgets(2));
    // The dinner's account is v2: the first question's offer.
    await tester.tap(find.text(v2).first);
    await tester.pumpAndSettle();
    expect(
      find.text(
        importAccountChosenWords(
          '現金',
          importAccountChoiceWords('現金', homeCode, archived: false, place: 2),
          examples: const [(day: '2026-10-03', amount: '300', what: '晚餐')],
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a line of an account the import adds '
      'shows in its currency, and a transfer into it by its name', (
    tester,
  ) async {
    final source = FakeBook(
      accounts: [
        Account('cash', '現金', AccountKind.cash, 0),
        Account('trip', '旅費', AccountKind.bank, 0, currency: 'USD'),
      ],
    );
    _clipboard(
      tester,
      () => toCsv(source.account, [
        Entry(
          id: 'f1',
          date: DateTime.utc(2026, 10, 3),
          type: EntryType.expense,
          amount: 1250,
          account: 'trip',
          category: '飲食日常',
        ),
        Entry(
          id: 'f2',
          date: DateTime.utc(2026, 10, 4),
          type: EntryType.transfer,
          amount: 3200,
          account: 'cash',
          to: 'trip',
          received: 1000,
        ),
      ]),
    );
    final book = FakeBook(rates: {'USD': (32.0, FoundOn.theDay)});
    final tap = await _open(tester, FakeReads(book));
    await tap('貼上');
    await tap('10/3 週六');
    expect(find.text('1250 USD'), findsOneWidget);
    expect(find.text('1250 $homeCode'), findsNothing);
    expect(find.text(ImportPageWords.transferTo('旅費')), findsOneWidget);
    expect(find.text(ImportPageWords.transferTo('trip')), findsNothing);
  });

  testWidgets('an account renamed in the book is asked '
      'about by what the book calls it now, it first', (tester) async {
    const text =
        '日期,類型,金額,帳戶,分類,帳戶編號\n'
        '2026-10-01,支出,300,現金,飲食日常,w1\n';
    _clipboard(tester, () => text);
    final book = FakeBook(
      accounts: [Account('w1', '老公現金', AccountKind.cash, 0)],
    );
    final tap = await _open(tester, FakeReads(book));
    await tap(ImportPageWords.paste);
    expect(
      find.text(
        importAccountQuestionWords(
          '現金',
          1,
          1,
          examples: [_examples.first],
          renamed: '老公現金',
        ),
      ),
      findsOneWidget,
    );
    await tap(
      importAccountChoiceWords(
        '老公現金',
        homeCode,
        archived: false,
        about: importAccountLatestWords(null),
      ),
    );
    await tap('匯入 1 筆');
    expect(book.entries.single.account, 'w1');
  });

  testWidgets('to add one that joins the one this import '
      'adds says so, asked and answered', (tester) async {
    // The file's id is of no id's shape: the account added for it is
    // made anew each read; a line by hand of its name joins it.
    const text =
        '日期,類型,金額,帳戶,分類,帳戶編號\n'
        '2026-10-01,支出,300,現金,飲食日常,a:b\n'
        '2026-10-02,支出,500,現金,飲食日常,\n';
    _clipboard(tester, () => text);
    final book = FakeBook(
      accounts: [
        Account('w1', '現金', AccountKind.cash, 0),
        Account('w2', '現金', AccountKind.cash, 0),
      ],
    );
    final reads = FakeReads(book);
    final tap = await _open(tester, reads);
    await tap(ImportPageWords.paste);
    // The file's account first: the line by hand's question then joins.
    await tester.tap(find.text(importAccountAddWords('現金')).first);
    await tester.pumpAndSettle();
    final joins = importAccountAddWords('現金', joins: true);
    expect(find.text(joins), findsOneWidget);
    await tap(joins);
    expect(find.text(importAccountChosenWords('現金', joins)), findsOneWidget);
    await tap('匯入 2 筆');
    expect(reads.added, ['現金']);
    expect({for (final e in book.entries) e.account}, hasLength(1));
  });
}
