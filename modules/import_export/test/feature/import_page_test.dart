import 'package:design/components/boards.dart' show QuoteRow;
import 'package:design/components/marks.dart' show TickSwitch;
import 'package:design/keys.dart';
import 'package:design/display/amount.dart' show countOf, CountUnit;
import 'package:domain/data_exchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/feature/import_looks.dart';
import 'package:ledger_import_export/src/feature/import_page.dart';
import 'package:ledger_import_export/src/model/import_reads.dart';
import 'package:ledger_import_export/src/calc/import_file.dart'
    show UntypedReading, importPasteMaxChars, readApartFrom;
import 'package:ledger_import_export/src/model/words.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

/// The clipboard holds [text] for the test.
void clipboard(WidgetTester tester, String text) {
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

/// A button that opens the import on [book].
Widget opener(ImportExportBook book, {bool invoices = false}) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => importInto(context, book, invoices: invoices),
        child: const Text('open'),
      ),
    ),
  ),
);

Future<void> tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  late FakeBook book;
  late FakeReads reads;
  late FakeLooks looks;
  ImportExportBook made({ImportFiles? files, bool hidden = false}) {
    reads = FakeReads(book, files: files);
    return ImportExportBook(reads, FakeView(hidden: hidden), looks.looks);
  }

  setUp(() {
    book = FakeBook();
    looks = FakeLooks();
  });

  const csv =
      '日期,類型,金額,帳戶,分類,商家,標籤,備註\n'
      '2026-10-01,支出,120,現金,飲食日常,早餐店,家用,蛋餅\n'
      '2026-10-01,收入,500,現金,新的分類,,,紅包\n'
      '2026-10-02,支出,10,美元,飲食日常,,,\n'
      '看不懂,支出,80,現金\n';

  testWidgets('with no account to import into, nothing opens', (tester) async {
    looks.hasAccount = false;
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    expect(looks.log, ['ensure']);
    expect(find.text('匯入 CSV'), findsNothing);
  });

  testWidgets('pasted, the lines are shown by day with what they add, and '
      '匯入 adds them at once with 復原', (tester) async {
    clipboard(tester, csv);
    book = FakeBook(rates: {'USD': (32.0, FoundOn.todayEarlierTooOld)});
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    expect(find.text('匯入 CSV'), findsOneWidget);
    // Without files only pasting is offered.
    expect(find.text('選檔案'), findsNothing);
    await tap(tester, '貼上');
    expect(find.text('3 筆'), findsOneWidget);
    expect(find.text('合計 +380、−USD 10.00'), findsOneWidget);
    expect(find.text('＋ 新的分類'), findsOneWidget);
    expect(find.textContaining('too old'), findsOneWidget);
    expect(find.text('沒填帳戶時記到'), findsOneWidget);
    expect(find.text('現金 ›'), findsOneWidget);
    // The lines left out, and why.
    await tap(tester, '略過 1 行 ⓘ');
    expect(find.text(importSkippedTitle(1)), findsOneWidget);
    expect(find.textContaining('第 5 行'), findsOneWidget);
    await tap(tester, '知道了');
    // Unticked and ticked again by its row.
    await tap(tester, '早餐店');
    expect(find.text('匯入 2 筆'), findsOneWidget);
    await tap(tester, '早餐店');
    expect(find.text('匯入 3 筆'), findsOneWidget);
    await tap(tester, '匯入 3 筆');
    expect(book.entries, hasLength(3));
    expect(reads.added, ['新的分類']);
    expect(find.text('已匯入 3 筆紀錄'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    expect(book.entries, isEmpty);
  });

  testWidgets('a file adding a great many accounts and categories says so, '
      'and asks before adding them', (tester) async {
    final lines = StringBuffer('日期,類型,金額,帳戶,分類\n');
    for (var i = 0; i < 20; i++) {
      lines.writeln('2026-10-03,支出,1,帳$i,類$i');
    }
    clipboard(tester, lines.toString());
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.text(importManyAddedWords(20, 20)), findsOneWidget);
    // 取消 adds nothing.
    await tap(tester, '匯入 20 筆');
    expect(find.text(importManyAddedAsk(20, 20)), findsOneWidget);
    await tester.tap(find.byKey(Keys.confirmCancel));
    await tester.pumpAndSettle();
    expect(book.entries, isEmpty);
    // 仍要匯入 adds them.
    await tap(tester, '匯入 20 筆');
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    expect(book.entries, hasLength(20));
  });

  testWidgets('a few accounts and categories added are not asked about', (
    tester,
  ) async {
    clipboard(tester, csv);
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.textContaining('數量很多'), findsNothing);
  });

  testWidgets('hidden amounts are dots; nothing ticked adds nothing', (
    tester,
  ) async {
    clipboard(tester, '日期,類型,金額,帳戶\n2026-10-02,支出,10,美元\n');
    await tester.pumpWidget(opener(made(hidden: true)));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.textContaining('合計 ••••'), findsOneWidget);
    await tester.tap(find.byType(TickSwitch));
    await tester.pumpAndSettle();
    expect(find.text('沒有勾選的紀錄'), findsOneWidget);
    await tap(tester, '沒有勾選的紀錄');
    expect(book.entries, isEmpty);
  });

  testWidgets('a refusal is said and nothing is added', (tester) async {
    clipboard(tester, csv);
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    reads.refuse = true;
    await tap(tester, '匯入 3 筆');
    expect(find.text('refused'), findsOneWidget);
    expect(book.entries, isEmpty);
    expect(find.text('匯入 CSV'), findsOneWidget);
  });

  testWidgets('an empty clipboard is said', (tester) async {
    clipboard(tester, '  ');
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.text('剪貼簿是空的'), findsOneWidget);
  });

  testWidgets('another account is chosen and the lines read again', (
    tester,
  ) async {
    clipboard(tester, '日期,類型,金額\n2026-10-02,支出,10\n');
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    await tap(tester, '現金 ›');
    expect(looks.log.last, 'pick 沒填帳戶時記到 cash,card,usd,loan,broker');
    looks.account = 'card';
    await tap(tester, '現金 ›');
    expect(find.text('國泰卡 ›'), findsOneWidget);
  });

  testWidgets('a transfer says where it goes', (tester) async {
    clipboard(tester, '日期,類型,金額,帳戶,轉入帳戶\n2026-10-02,轉帳,10,現金,國泰卡\n');
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.text('轉到 國泰卡'), findsOneWidget);
  });

  group('a file chosen', () {
    Future<void> pick(WidgetTester tester, FakeFiles files) async {
      await tester.pumpWidget(opener(made(files: files)));
      await tap(tester, 'open');
      await tap(tester, '選檔案');
    }

    testWidgets('is read', (tester) async {
      await pick(
        tester,
        FakeFiles(
          read: const TextRead(
            '日期,類型,金額\n2026-10-02,支出,10\n',
            TextEncoding.utf8,
          ),
        ),
      );
      expect(find.text('匯入 1 筆'), findsOneWidget);
    });

    testWidgets('that cannot be read says so', (tester) async {
      await pick(tester, FakeFiles(read: const TextUnreadable()));
      expect(find.text(importUnreadableFileWords), findsOneWidget);
    });

    testWidgets('left unchosen does nothing', (tester) async {
      await pick(tester, FakeFiles());
      expect(find.text('貼上'), findsOneWidget);
    });

    testWidgets('too large says how large a file may be', (tester) async {
      await pick(tester, FakeFiles(readError: const TooLarge(1000)));
      expect(find.text(importFileTooLargeWords(1000)), findsOneWidget);
      expect(looks.log, contains('record 讀取匯入檔'));
    });

    testWidgets('failing otherwise says it cannot be read', (tester) async {
      await pick(tester, FakeFiles(readError: const FormatException('x')));
      expect(find.text(importUnreadableFileWords), findsOneWidget);
    });
  });

  testWidgets('匯入電子發票 says a paper invoice is scanned in 記一筆 '
      '(UX-05)', (tester) async {
    await tester.pumpWidget(opener(made(), invoices: true));
    await tap(tester, 'open');
    expect(find.textContaining('紙本發票的 QR Code 請在「記一筆」按「掃發票」'), findsOneWidget);
  });

  testWidgets('pasted text with no invoice says so, and 重新貼上 reads the '
      'clipboard again', (tester) async {
    await tester.pumpWidget(opener(made(), invoices: true));
    await tap(tester, 'open');
    clipboard(tester, '這不是發票 hello,world\n123');
    await tap(tester, '貼上');
    expect(find.text(invoiceNothingReadWords(2)), findsOneWidget);
    expect(find.text('略過 2 行 ⓘ'), findsOneWidget);
    clipboard(
      tester,
      'M|手機條碼|x|2026/10/03|x|全聯|AB12345678|268|開立\n'
      'D|AB12345678|1|鮮奶 2 瓶\n',
    );
    await tap(tester, ImportPageWords.pasteAgain);
    expect(find.text('匯入 1 筆'), findsOneWidget);
    expect(find.text(ImportPageWords.pasteAgain), findsNothing);
  });

  testWidgets('pasted text longer than an import reads is refused, said so', (
    tester,
  ) async {
    await tester.pumpWidget(opener(made(), invoices: true));
    await tap(tester, 'open');
    clipboard(tester, 'x' * (importPasteMaxChars + 1));
    await tap(tester, '貼上');
    expect(find.text(ImportPageWords.pastedTooLong), findsOneWidget);
    expect(find.text('貼上'), findsOneWidget);
  });

  group('invoices are paid from', () {
    Future<void> payer(WidgetTester tester, String name) async {
      await tester.pumpWidget(opener(made(), invoices: true));
      await tap(tester, 'open');
      expect(find.text('匯入電子發票'), findsOneWidget);
      clipboard(
        tester,
        'M|手機條碼|x|2026/10/03|x|全聯|AB12345678|268|開立\n'
        'D|AB12345678|1|鮮奶 2 瓶\n',
      );
      await tap(tester, '貼上');
      expect(find.text('$name ›'), findsOneWidget);
    }

    testWidgets('a card in NT\$ first', (tester) async {
      await payer(tester, '國泰卡');
      looks.account = 'cash';
      await tap(tester, '國泰卡 ›');
      expect(looks.log.last, 'pick 用哪個帳戶付款 cash,card,loan,broker');
    });

    testWidgets('else the first account in NT\$', (tester) async {
      book = FakeBook(
        accounts: [
          const Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
          const Account('cash', '現金', AccountKind.cash, 0),
        ],
      );
      await payer(tester, '現金');
    });

    testWidgets('else the first account', (tester) async {
      book = FakeBook(
        accounts: [
          const Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
        ],
      );
      await payer(tester, '美元');
    });
  });

  testWidgets('a flip that makes an entry of a line read before keeps '
      'the lines left out by their line, not their place (review 83, 3)', (
    tester,
  ) async {
    book = FakeBook(
      entries: [
        Entry(
          id: 'b',
          date: DateTime.utc(2026, 10, 1),
          type: EntryType.expense,
          amount: 100,
          account: 'cash',
          category: '飲食日常',
          merchant: '早餐店',
        ),
      ],
    );
    // Read plain, the −500 is a refund of more than the 100 spent: left
    // out. Read signed, it is spending, before the two incomes.
    clipboard(
      tester,
      '日期,類型,金額,帳戶,分類,商家,退款對象\n'
      '2026-10-02,支出,-500,現金,飲食日常,早餐店,b\n'
      '2026-10-03,收入,120,現金,薪資收入,甲公司,\n'
      '2026-10-04,收入,90,現金,薪資收入,乙公司,\n',
    );
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.text('略過 1 行 ⓘ'), findsOneWidget);
    await tap(tester, '甲公司');
    expect(find.text('匯入 1 筆'), findsOneWidget);
    await tester.tap(find.byKey(Keys.importFlipSigns));
    await tester.pumpAndSettle();
    expect(find.text('略過 1 行 ⓘ'), findsNothing);
    await tap(tester, '匯入 2 筆');
    expect([
      for (final e in book.entries) e.merchant,
    ], unorderedEquals(['早餐店', '早餐店', '乙公司']));
  });

  group('D147: a positive 支出 of a signed file', () {
    const signed =
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-01,支出,-300,現金,飲食日常,早餐店\n'
        '2026-10-02,支出,-80,現金,飲食日常,早餐店\n'
        '2026-10-03,支出,-60,現金,飲食日常,早餐店\n'
        '2026-10-04,支出,45,現金,飲食日常,測試小舖\n';

    Future<void> pasted(WidgetTester tester, String text) async {
      clipboard(tester, text);
      await tester.pumpWidget(opener(made()));
      await tap(tester, 'open');
      await tap(tester, '貼上');
    }

    testWidgets('is unticked with why, and 改記成支出 books it as spending', (
      tester,
    ) async {
      await pasted(tester, signed);
      expect(find.text('匯入 3 筆'), findsOneWidget);
      expect(find.textContaining(importPositiveSpendingWords), findsOneWidget);
      await tap(tester, importReadAsWords(spending: true));
      expect(find.text('匯入 4 筆'), findsOneWidget);
      await tap(tester, importReadAsWords(spending: false));
      await tap(tester, importReadAsWords(spending: true));
      await tap(tester, '匯入 4 筆');
      expect(
        book.entries.singleWhere((e) => e.merchant == '測試小舖').type,
        EntryType.expense,
      );
    });

    testWidgets('a flip of the file ticks it as plain spending, and flags '
        'it again flipped back (review 80, 5)', (tester) async {
      await pasted(tester, signed);
      expect(find.text(signedSpendingWords), findsNothing);
      await tester.tap(find.byKey(Keys.importFlipSigns));
      await tester.pumpAndSettle();
      expect(find.textContaining(importPositiveSpendingWords), findsNothing);
      expect(find.text('匯入 4 筆'), findsOneWidget);
      await tester.tap(find.byKey(Keys.importFlipSigns));
      await tester.pumpAndSettle();
      expect(find.text('匯入 3 筆'), findsOneWidget);
    });

    testWidgets('one the book would refuse as spending offers no change '
        '(review 80, 6)', (tester) async {
      await pasted(
        tester,
        '日期,類型,金額,帳戶,分類,商家\n'
        '2026-10-01,支出,-300,現金,飲食日常,早餐店\n'
        '2026-10-02,支出,-80,現金,飲食日常,早餐店\n'
        '2026-10-03,支出,-60,現金,飲食日常,早餐店\n'
        '2026-10-04,支出,45,現金,飲食日常=30;交通=5,測試小舖\n',
      );
      expect(find.textContaining('不能記成支出'), findsOneWidget);
      expect(find.text(importReadAsWords(spending: true)), findsNothing);
    });

    testWidgets('R84-9: one the same as a purchase kept with no mark starts '
        'ticked as its refund, with why', (tester) async {
      final held = Entry(
        id: 'f',
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.expense,
        amount: 45,
        account: 'cash',
        category: '飲食日常',
        merchant: '測試小舖',
      );
      book.entries.add(held);
      await pasted(tester, signed);
      expect(find.textContaining(importMaybeBookedWords(held)), findsOneWidget);
      expect(find.text('匯入 4 筆'), findsOneWidget);
      expect(find.text(importReadAsWords(spending: true)), findsNothing);
      // Unticked, it is left: the purchase it may have been booked as.
      final why = find.textContaining(importMaybeBookedWords(held));
      await tester.tap(why);
      await tester.pumpAndSettle();
      expect(find.text('匯入 3 筆'), findsOneWidget);
      await tester.tap(why);
      await tester.pumpAndSettle();
      await tap(tester, '匯入 4 筆');
      expect(book.entries.where((e) => e.refundOf == 'f').single.amount, 45);
    });

    testWidgets('R88-1: left out, the import marks the purchase as that '
        'line', (tester) async {
      final held = Entry(
        id: 'f',
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.expense,
        amount: 45,
        account: 'cash',
        category: '飲食日常',
        merchant: '測試小舖',
      );
      book.entries.add(held);
      await pasted(tester, signed);
      await tester.tap(find.textContaining(importMaybeBookedWords(held)));
      await tester.pumpAndSettle();
      await tap(tester, '匯入 3 筆');
      expect(
        book.entries.singleWhere((e) => e.id == 'f').mark,
        EntryMark.readAsSpending,
      );
      expect(book.entries.where((e) => e.refundOf == 'f'), isEmpty);
    });

    testWidgets('R97-5: the note counts the marks the book took', (
      tester,
    ) async {
      final held = Entry(
        id: 'f',
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.expense,
        amount: 45,
        account: 'cash',
        category: '飲食日常',
        merchant: '測試小舖',
      );
      book.entries.add(held);
      await pasted(tester, signed);
      await tester.tap(find.textContaining(importMaybeBookedWords(held)));
      await tester.pumpAndSettle();
      // Marked meanwhile, on another device say: this import marks none.
      book.entries[book.entries.indexOf(held)] = held.withLinks(
        mark: EntryMark.invoice,
      );
      await tap(tester, '匯入 3 筆');
      expect(find.text(importDoneWords(3, 0)), findsOneWidget);
      expect(
        book.entries.singleWhere((e) => e.id == 'f').mark,
        EntryMark.invoice,
      );
    });

    testWidgets('R100-7: answers only, each gone stale by the tap: nothing '
        'changed is said, with no 復原', (tester) async {
      final held = Entry(
        id: 'f',
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.expense,
        amount: 45,
        account: 'cash',
        category: '飲食日常',
        merchant: '測試小舖',
      );
      book.entries.add(held);
      await tester.binding.setSurfaceSize(const Size(800, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pasted(tester, signed);
      final ticks = find.byType(TickSwitch);
      for (var i = 0; i < 4; i++) {
        await tester.tap(ticks.at(i));
        await tester.pumpAndSettle();
      }
      book.entries[book.entries.indexOf(held)] = held.withLinks(
        mark: EntryMark.invoice,
      );
      await tap(tester, importMarkOnlyWords(1));
      expect(find.text(importNothingMarkedWords), findsOneWidget);
      expect(find.text('復原'), findsNothing);
      expect(book.entries.single.mark, EntryMark.invoice);
    });

    testWidgets('R94-2: with only answers to keep, the button and the note '
        'say so, not 匯入 0 筆', (tester) async {
      final held = Entry(
        id: 'f',
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.expense,
        amount: 45,
        account: 'cash',
        category: '飲食日常',
        merchant: '測試小舖',
      );
      book.entries.add(held);
      // Tall enough for every line to be drawn.
      await tester.binding.setSurfaceSize(const Size(800, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pasted(tester, signed);
      // Every line left out: the three purchases and the asked one.
      final ticks = find.byType(TickSwitch);
      expect(ticks, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        await tester.tap(ticks.at(i));
        await tester.pumpAndSettle();
      }
      expect(find.text('沒有勾選的紀錄'), findsNothing);
      await tap(tester, importMarkOnlyWords(1));
      expect(find.text(importDoneWords(0, 1)), findsOneWidget);
      expect(find.text('已記下 1 筆消費是改記的'), findsOneWidget);
      expect(book.entries.single.mark, EntryMark.readAsSpending);
    });
  });

  test('R94-2: the note names what was added and what was noted', () {
    expect(importDoneWords(3, 0), '已匯入 3 筆紀錄');
    expect(importDoneWords(3, 1), '已匯入 3 筆紀錄，並記下 1 筆消費是改記的');
    expect(importMarkOnlyWords(2), '記下 2 筆是改記的');
  });

  testWidgets('review 91, R91-4: unticking a purchase unticks its refund; '
      'ticking the refund ticks it back', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    clipboard(
      tester,
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-01,支出,-300,現金,飲食日常,早餐店\n'
      '2026-10-02,支出,-80,現金,飲食日常,早餐店\n'
      '2026-10-03,支出,-4321,現金,飲食日常,無此店\n'
      '2026-10-04,支出,1000,現金,飲食日常,無此店\n',
    );
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.text('匯入 4 筆'), findsOneWidget);
    final ticks = find.byType(TickSwitch);
    bool ticked(int i) => tester.widget<TickSwitch>(ticks.at(i)).value;
    // The purchase is the third line, its refund the fourth, as shown.
    final purchase = find.ancestor(
      of: find.text('4321 TWD'),
      matching: find.byType(QuoteRow),
    );
    await tester.tap(purchase);
    await tester.pumpAndSettle();
    expect(find.text('匯入 2 筆'), findsOneWidget);
    expect(
      [for (var i = 0; i < 4; i++) ticked(i)].where((t) => t),
      hasLength(2),
    );
    final refund = find.ancestor(
      of: find.text('1000 TWD'),
      matching: find.byType(QuoteRow),
    );
    await tester.tap(refund);
    await tester.pumpAndSettle();
    expect(find.text('匯入 4 筆'), findsOneWidget);
  });

  testWidgets('review 100, R100-2: after a flip of the signs, a refund of a '
      'purchase left out shows unticked, as it is not booked', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    clipboard(
      tester,
      '日期,類型,金額,帳戶,分類,商家\n'
      '2026-10-01,支出,-300,現金,飲食日常,早餐店\n'
      '2026-10-02,支出,-80,現金,飲食日常,早餐店\n'
      '2026-10-03,支出,30,現金,飲食日常,全聯\n'
      '2026-10-04,支出,-10,現金,飲食日常,全聯\n',
    );
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    Finder rowOf(String amount) =>
        find.ancestor(of: find.text(amount), matching: find.byType(QuoteRow));
    bool ticked(String amount) => tester
        .widget<TickSwitch>(
          find.descendant(of: rowOf(amount), matching: find.byType(TickSwitch)),
        )
        .value;
    // The positive 支出 asked about: ticked, then unticked again.
    await tester.tap(rowOf('30 TWD'));
    await tester.pumpAndSettle();
    await tester.tap(rowOf('30 TWD'));
    await tester.pumpAndSettle();
    expect(ticked('30 TWD'), isFalse);
    // Read plain: 30 is a purchase, left out; -10 its refund, left out too.
    await tester.tap(find.byKey(Keys.importFlipSigns));
    await tester.pumpAndSettle();
    expect(ticked('30 TWD'), isFalse);
    expect(ticked('10 TWD'), isFalse);
    // Ticked, the refund ticks its purchase.
    await tester.tap(rowOf('10 TWD'));
    await tester.pumpAndSettle();
    expect(ticked('30 TWD'), isTrue);
    expect(ticked('10 TWD'), isTrue);
  });

  testWidgets('D155: a file with no 類型 asks what its positive amounts '
      'are; nothing is imported before', (tester) async {
    clipboard(
      tester,
      '日期,金額,帳戶,分類,商家\n'
      '2026-10-04,120,現金,飲食日常,麵店\n'
      '2026-10-04,-50,現金,飲食日常,沒來過\n',
    );
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.text(importUntypedQuestionWords), findsOneWidget);
    expect(find.text(importUntypedFirstWords), findsOneWidget);
    // The button waits: a tap imports nothing.
    await tester.tap(find.text(importUntypedFirstWords));
    await tester.pumpAndSettle();
    expect(book.entries, isEmpty);
    await tap(tester, importUntypedAnswerWords(UntypedReading.spending));
    expect(
      find.text(importUntypedReadWords(UntypedReading.spending)),
      findsOneWidget,
    );
    expect(find.text('匯入 2 筆'), findsOneWidget);
    // Read the other way, then imported.
    await tap(tester, importUntypedOtherWords(UntypedReading.spending));
    expect(
      find.text(importUntypedReadWords(UntypedReading.income)),
      findsOneWidget,
    );
    await tap(tester, '匯入 2 筆');
    expect(
      [for (final e in book.entries) e.type],
      [EntryType.income, EntryType.expense],
    );
  });

  group('review 110: a file with no 類型', () {
    const untyped =
        '日期,金額,商家\n'
        '2026-10-04,120,麵店\n'
        '2026-10-05,80,飯店\n';

    Future<void> pasted(WidgetTester tester, String text) async {
      clipboard(tester, text);
      await tester.pumpWidget(opener(made()));
      await tap(tester, 'open');
      await tap(tester, '貼上');
    }

    testWidgets('R110-3: 改成… keeps the lines unticked', (tester) async {
      await pasted(tester, untyped);
      await tap(tester, importUntypedAnswerWords(UntypedReading.spending));
      await tap(tester, '麵店');
      expect(find.text('匯入 1 筆'), findsOneWidget);
      await tap(tester, importUntypedOtherWords(UntypedReading.spending));
      expect(find.text('匯入 1 筆'), findsOneWidget);
      await tap(tester, '匯入 1 筆');
      expect(
        [for (final e in book.entries) (e.merchant, e.type)],
        [('飯店', EntryType.income)],
      );
    });

    testWidgets('R110-4: while asked, the card counts the lines waiting, '
        'with no total', (tester) async {
      await pasted(tester, untyped);
      expect(find.text(importUntypedWaitingWords(2)), findsOneWidget);
      expect(find.text('0 筆'), findsNothing);
      expect(find.textContaining('合計'), findsNothing);
      await tap(tester, importUntypedAnswerWords(UntypedReading.income));
      expect(find.textContaining('合計'), findsOneWidget);
    });

    testWidgets('R110-4: a file of only its head asks nothing', (tester) async {
      await pasted(tester, '日期,金額,商家\n');
      expect(find.text(importUntypedQuestionWords), findsNothing);
    });

    testWidgets('R110-5: the question is a heading; the answer is focused '
        'and said', (tester) async {
      final semantics = tester.ensureSemantics();
      await pasted(tester, untyped);
      expect(
        tester.getSemantics(find.text(importUntypedQuestionWords)),
        isSemantics(isHeader: true),
      );
      await tap(tester, importUntypedAnswerWords(UntypedReading.spending));
      final said = find.text(importUntypedReadWords(UntypedReading.spending));
      expect(tester.getSemantics(said), isSemantics(isLiveRegion: true));
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'importUntypedRead',
      );
      semantics.dispose();
    });

    testWidgets('R110-6: 正數是支出 on a file mostly negative is cautioned', (
      tester,
    ) async {
      await pasted(
        tester,
        '日期,金額,商家\n'
        '2026-10-01,-120,甲\n'
        '2026-10-02,-80,乙\n'
        '2026-10-03,-60,丙\n'
        '2026-10-04,45,丁\n',
      );
      await tap(tester, importUntypedAnswerWords(UntypedReading.spending));
      expect(find.text(importUntypedCautionWords), findsOneWidget);
      await tap(tester, importUntypedOtherWords(UntypedReading.spending));
      expect(find.text(importUntypedCautionWords), findsNothing);
    });

    testWidgets('R110-6: a file mostly positive is not cautioned', (
      tester,
    ) async {
      await pasted(tester, untyped);
      await tap(tester, importUntypedAnswerWords(UntypedReading.spending));
      expect(find.text(importUntypedCautionWords), findsNothing);
    });
  });

  testWidgets('review 110, R110-7: another 沒填帳戶時 account keeps the '
      'lines unticked and those read the other way', (tester) async {
    clipboard(
      tester,
      '日期,類型,金額,分類,商家\n'
      '2026-10-01,支出,-300,飲食日常,早餐店\n'
      '2026-10-02,支出,-80,飲食日常,麵店\n'
      '2026-10-03,支出,-60,飲食日常,飯店\n'
      '2026-10-04,支出,45,飲食日常,測試小舖\n',
    );
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    await tap(tester, importReadAsWords(spending: true));
    // Below the fold, the rows newest first.
    await tester.ensureVisible(find.text('麵店', skipOffstage: false));
    await tester.pumpAndSettle();
    await tap(tester, '麵店');
    expect(find.text('匯入 3 筆'), findsOneWidget);
    looks.account = 'card';
    await tester.ensureVisible(find.text('現金 ›', skipOffstage: false));
    await tester.pumpAndSettle();
    await tap(tester, '現金 ›');
    expect(find.text('國泰卡 ›'), findsOneWidget);
    expect(find.text('匯入 3 筆'), findsOneWidget);
    await tap(tester, '匯入 3 筆');
    expect(
      book.entries.singleWhere((e) => e.merchant == '測試小舖').type,
      EntryType.expense,
    );
    expect(book.entries.map((e) => e.merchant), isNot(contains('麵店')));
    expect(book.entries.every((e) => e.account == 'card'), isTrue);
  });

  testWidgets('review 110, R110-8: a file that fails to read apart is said '
      'and recorded', (tester) async {
    looks.readError = StateError('isolate');
    clipboard(tester, longFile);
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    expect(find.text(importUnreadableFileWords), findsOneWidget);
    expect(looks.log, contains('record 讀取匯入檔'));
    // Recorded with where it failed (review 113, R113-6).
    expect(looks.stacks, hasLength(1));
  });

  testWidgets('review 113, R113-3: a read that fails after another 沒填帳戶時 '
      'account keeps the account the lines shown were read on', (tester) async {
    const lines = readApartFrom ~/ 21 + 1;
    clipboard(tester, '日期,類型,金額,商家\n${'2026-10-04,支出,120,麵店\n' * lines}');
    await tester.pumpWidget(opener(made()));
    await tap(tester, 'open');
    await tap(tester, '貼上');
    final importAll = '匯入 ${countOf(lines, CountUnit.entries)}';
    expect(find.text(importAll), findsOneWidget);
    looks.readError = StateError('isolate');
    looks.account = 'card';
    await tester.ensureVisible(find.text('現金 ›', skipOffstage: false));
    await tester.pumpAndSettle();
    await tap(tester, '現金 ›');
    expect(find.text(importUnreadableFileWords), findsOneWidget);
    expect(looks.log, contains('record 讀取匯入檔'));
    expect(find.text('現金 ›'), findsOneWidget);
    expect(find.text('國泰卡 ›'), findsNothing);
    looks.readError = null;
    // The note gone from over the lines.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    // Drawn again, a line unticked: still the account the lines were
    // read on, and booked there.
    await tester.ensureVisible(find.text('麵店', skipOffstage: false).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('麵店').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('現金 ›', skipOffstage: false));
    await tester.pumpAndSettle();
    expect(find.text('現金 ›'), findsOneWidget);
    expect(find.text('國泰卡 ›'), findsNothing);
    await tap(tester, '匯入 ${countOf(lines - 1, CountUnit.entries)}');
    expect(book.entries, hasLength(lines - 1));
    expect(book.entries.every((e) => e.account == 'cash'), isTrue);
  });
}

/// A file long enough to be read apart.
final longFile = '日期,金額,商家\n${'2026-10-04,120,麵店\n' * (readApartFrom ~/ 16)}';
