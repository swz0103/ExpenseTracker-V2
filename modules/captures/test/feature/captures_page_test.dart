import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/src/feature/captures_page.dart';
import 'package:ledger_captures/src/feature/bill_sheet.dart';
import 'package:ledger_captures/src/feature/mail_sheet.dart';
import 'package:ledger_captures/src/feature/statements_sheet.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import '../support/screen.dart';

void main() {
  late FakeFrame frame;

  Future<FakeBook> show(
    WidgetTester tester,
    FakeBook book, {
    NoticeAccess access = const NoNotices(),
    MailAccess mail = const NoMail(),
    String? picked,
    String? stock,
    List<String>? asked,
    bool refused = false,
  }) async {
    frame = FakeFrame(book);
    await onScreen(
      tester,
      CapturesPage(
        scope: scopeOf(
          book,
          frame: frame,
          access: access,
          mail: mail,
          picked: picked,
          stock: stock,
          asked: asked,
          refused: refused,
        ),
      ),
    );
    return book;
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  testWidgets('what waits is ticked and booked in one go, and 復原 has it '
      'wait again', (tester) async {
    final book = await show(
      tester,
      FakeBook([captureOf('a'), captureOf('b', amount: 1200, merchant: '書店')]),
    );
    expect(find.text('日常卡'), findsOneWidget);
    expect(find.text('入帳 2 筆 · 1,275'), findsOneWidget);
    await tap(tester, find.text('入帳 2 筆 · 1,275'));
    expect(book.stateOf('a'), CaptureState.booked);
    expect(
      [for (final e in book.entries) (e.id, e.account)],
      [('capture-a', 'cube'), ('capture-b', 'cube')],
    );
    expect(find.text('已入帳 2 筆'), findsOneWidget);
    expect(find.text('都處理完了'), findsOneWidget);
    expect(find.textContaining('入帳 0'), findsNothing);
    await tap(tester, find.text('復原'));
    expect(book.entries, isEmpty);
    expect(book.waiting, hasLength(2));
  });

  testWidgets('one unticked stays; what is ticked is left out by 略過', (
    tester,
  ) async {
    final book = await show(
      tester,
      FakeBook([captureOf('a'), captureOf('b', amount: 1200)]),
    );
    await tap(tester, tickOf('b'));
    expect(find.text('入帳 1 筆 · 75'), findsOneWidget);
    await tap(tester, find.text('略過'));
    expect(book.stateOf('a'), CaptureState.ignored);
    expect(book.stateOf('b'), CaptureState.waiting);
    expect(book.entries, isEmpty);
    expect(find.text('已略過 1 筆'), findsOneWidget);
    // Nothing ticked: neither button does anything.
    expect(find.text('入帳'), findsOneWidget);
    for (final button in tester.widgetList<FilledButton>(
      find.byType(FilledButton),
    )) {
      expect(button.onPressed, isNull);
    }
    await tap(tester, tickOf('b'));
    expect(find.text('入帳 1 筆 · 1,200'), findsOneWidget);
  });

  testWidgets('one the book seems to have starts unticked and says so', (
    tester,
  ) async {
    await show(tester, FakeBook([captureOf('a')], [written('e')]));
    expect(find.textContaining('像是記過了', findRichText: true), findsOneWidget);
    expect(find.text('入帳'), findsOneWidget);
    await tap(tester, tickOf('a'));
    expect(find.text('入帳 1 筆 · 75'), findsOneWidget);
  });

  testWidgets("one in a mail that may not be the bank's starts unticked and "
      'says so', (tester) async {
    await show(
      tester,
      FakeBook([
        captureOf('a', unverified: true),
        captureOf('b', amount: 1200),
        captureOf('c', amount: 0, text: '退款 75 元', unverified: true),
      ]),
    );
    expect(find.textContaining('未驗證', findRichText: true), findsNWidgets(2));
    expect(find.text('未驗證 · 退款 75 元'), findsOneWidget);
    expect(find.text('入帳 1 筆 · 1,200'), findsOneWidget);
    await tap(tester, tickOf('a'));
    expect(find.text('入帳 2 筆 · 1,275'), findsOneWidget);
  });

  testWidgets('a tap opens it in 記一筆, or the entry it already is', (
    tester,
  ) async {
    final book = await show(tester, FakeBook([captureOf('a')]));
    await tap(tester, find.text('早餐店'));
    expect(frame.composed?.id, 'capture-a');
    expect(frame.composed?.account, 'cube');
    book.entries = [frame.composed!];
    await tap(tester, find.text('早餐店'));
    expect(frame.asked, ['show capture-a']);
  });

  group('a card the book does not know', () {
    testWidgets('is asked for, and its purchases are then that card\'s', (
      tester,
    ) async {
      final asked = <String>[];
      final book = await show(
        tester,
        FakeBook([captureOf('a', lastFour: '5678')]),
        picked: 'other',
        asked: asked,
      );
      expect(find.text('末四碼 5678'), findsOneWidget);
      expect(tickOf('a'), findsNothing);
      // Nothing can be booked as it stands: no foot.
      expect(find.byType(FilledButton), findsNothing);
      await tap(tester, find.text('選卡片'));
      expect(asked, ['末四碼 5678 是哪張卡 / 都略過 / 5678']);
      expect(book.cards.last.fours, ['5678']);
      expect(find.text('以後末四碼 5678 就記在「另一張卡」'), findsOneWidget);
      expect(tickOf('a'), findsOneWidget);
      await tap(tester, find.text('復原'));
      expect(book.cards.last.fours, isEmpty);
    });

    testWidgets('can be none of them, which leaves them out', (tester) async {
      final book = await show(
        tester,
        FakeBook([captureOf('a', lastFour: '5678')]),
        picked: CaptureCard.none,
      );
      await tap(tester, find.text('選卡片'));
      expect(book.stateOf('a'), CaptureState.ignored);
    });

    testWidgets('changes nothing when the choice is closed', (tester) async {
      final book = await show(
        tester,
        FakeBook([captureOf('a', lastFour: '5678')]),
      );
      await tap(tester, find.text('選卡片'));
      expect(book.stateOf('a'), CaptureState.waiting);
      expect(book.cards.last.fours, isEmpty);
    });
  });

  testWidgets('the e-invoices are booked on the account picked for them', (
    tester,
  ) async {
    final asked = <String>[];
    final book = await show(
      tester,
      FakeBook([for (var i = 0; i < 9; i++) invoiced('i$i', amount: 10 + i)]),
      picked: 'cash',
      asked: asked,
    );
    expect(find.byType(FilledButton), findsNothing);
    await tap(tester, find.text('選帳戶'));
    expect(asked, ['這些發票從哪個帳戶付 / null / (現金, 日常卡, 另一張卡)']);
    // Those not shown yet are ticked, and counted, too.
    expect(find.text('入帳 9 筆 · 126'), findsOneWidget);
    expect(tickOf('i8'), findsNothing);
    await tap(tester, find.text('看全部 9 筆'));
    await tap(tester, tickOf('i8'));
    await tap(tester, find.text('入帳 8 筆 · 108'));
    expect({for (final e in book.entries) e.account}, {'cash'});
    expect(book.stateOf('i8'), CaptureState.waiting);
  });

  testWidgets('what pays the e-invoices stays when the choice is closed', (
    tester,
  ) async {
    await show(tester, FakeBook([invoiced('i')])..lastPayer = 'cash');
    await tap(tester, find.text('現金'));
    expect(find.text('現金'), findsOneWidget);
  });

  testWidgets('what could not be read is shown as written, opened with it as '
      'the note, or left out', (tester) async {
    final book = await show(
      tester,
      FakeBook([captureOf('a', amount: 0, merchant: '', text: '原文')]),
    );
    expect(find.text('讀不懂的'), findsOneWidget);
    expect(find.text('原文', findRichText: true), findsOneWidget);
    await tap(tester, find.text('國泰世華通知'));
    expect(frame.composed?.note, '原文');
    await tap(tester, find.text('都略過'));
    expect(book.stateOf('a'), CaptureState.ignored);
  });

  testWidgets('a change the book refuses is told as no change', (tester) async {
    final book = await show(tester, FakeBook([captureOf('a')]), refused: true);
    await tap(tester, find.text('入帳 1 筆 · 75'));
    expect(book.stateOf('a'), CaptureState.waiting);
    expect(find.text('復原'), findsNothing);
  });

  testWidgets('at the foot: those done with, and the reading while it is '
      'off', (tester) async {
    final access = FakeAccess();
    await show(
      tester,
      FakeBook([captureOf('a', state: CaptureState.ignored)]),
      access: access,
    );
    await tap(tester, find.text('處理過的'));
    await tap(tester, find.byTooltip('返回'));
    expect(frame.asked, ['open captures.done', 'back']);
    await tap(tester, find.text('讀刷卡通知'));
    await tap(tester, find.text('去開啟'));
    expect(access.opened, 1);
    access.on = true;
    await tester.pumpAndSettle();
    expect(find.text('讀刷卡通知'), findsNothing);
  });

  testWidgets('with nothing at all: only that it is done', (tester) async {
    await show(tester, FakeBook());
    expect(find.text('都處理完了'), findsOneWidget);
    expect(find.text('處理過的'), findsNothing);
    expect(find.text('讀刷卡通知'), findsNothing);
  });

  testWidgets('mail that is on but cannot be read says why, and goes to be '
      'connected again', (tester) async {
    final mail = FakeMail(on: true);
    await show(tester, FakeBook([captureOf('a')]), mail: mail);
    // Offline passes by itself: nothing for the person to do.
    mail.problem = '沒有連上，稍後再試';
    await tester.pump();
    expect(find.textContaining('稍後再試'), findsNothing);
    mail
      ..stuck = true
      ..problem = '要重新允許讀信';
    await tester.pump();
    await tap(tester, find.text('要重新允許讀信'));
    expect(find.byType(MailSheet), findsOneWidget);
    await tap(tester, find.text('重新連結'));
    mail.stuck = false;
    expect(mail.asked, ['connect']);
    expect(find.text('要重新允許讀信'), findsNothing);
  });

  testWidgets(
    "a bill's wrong password is told, and goes to where it is typed",
    (tester) async {
      final mail = FakeMail(on: true);
      await show(tester, FakeBook(), mail: mail);
      expect(find.text('信用卡帳單'), findsNothing);
      await mail.openBills('B123456789');
      await tester.pump();
      expect(find.text('密碼不對'), findsOneWidget);
      await tap(tester, find.text('信用卡帳單'));
      expect(find.byType(BillSheet), findsOneWidget);
    },
  );

  testWidgets("the broker's statements are told of only once they are to be "
      'read and do not open', (tester) async {
    final mail = FakeMail(on: true);
    await show(tester, FakeBook(), mail: mail);
    expect(find.text('證券對帳單'), findsNothing);
    await mail.openTrades('B123456789');
    await tester.pump();
    expect(find.text('密碼不對'), findsOneWidget);
    await tap(tester, find.text('證券對帳單'));
    expect(find.byType(StatementsSheet), findsOneWidget);
    await tester.enterText(find.byType(TextField), FakeMail.opensTrades);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('證券對帳單'), findsNothing);
  });

  group('trades in shares', () {
    testWidgets('are booked with the purchases, in one go and one 復原', (
      tester,
    ) async {
      final book = await show(
        tester,
        FakeBook([captureOf('a'), tradedOf('m.0'), tradedOf('m.1', day: 17)]),
      );
      // What was spent and what was traded add up to nothing together.
      await tap(tester, find.text('入帳 3 筆'));
      expect(
        [for (final e in book.entries) (e.id, e.type, e.account)],
        [
          ('capture-a', EntryType.expense, 'cube'),
          ('capture-m.1', EntryType.buy, 'bank'),
          ('capture-m.0', EntryType.buy, 'bank'),
        ],
      );
      expect(find.text('已入帳 3 筆'), findsOneWidget);
      await tap(tester, find.text('復原'));
      expect(book.entries, isEmpty);
      expect(book.waiting, hasLength(3));
    });

    testWidgets('unticked leave the purchases and their sum as they were', (
      tester,
    ) async {
      final book = await show(
        tester,
        FakeBook([captureOf('a'), tradedOf('m.0')]),
      );
      await tap(tester, tickOf('m.0'));
      await tap(tester, find.text('入帳 1 筆 · 75'));
      expect(book.stateOf('m.0'), CaptureState.waiting);
    });

    testWidgets('ticked are left out by 略過', (tester) async {
      final book = await show(tester, FakeBook([tradedOf('m.0')]));
      await tap(tester, find.text('略過'));
      expect(book.stateOf('m.0'), CaptureState.ignored);
      expect(book.entries, isEmpty);
    });

    testWidgets('wait for an account the first time, asked for once', (
      tester,
    ) async {
      final asked = <String>[];
      final book = FakeBook([tradedOf('m.0'), tradedOf('m.1', shares: 5)]);
      book.trades.lastAccount = null;
      await show(tester, book, picked: 'cash', asked: asked);
      expect(find.textContaining('入帳'), findsNothing);
      await tap(tester, find.text('選帳戶'));
      expect(asked, ['這些股票從哪個帳戶交割 / null / (交割戶, 現金)']);
      await tap(tester, find.text('入帳 2 筆'));
      expect([for (final e in book.entries) e.account], ['cash', 'cash']);
    });

    testWidgets('can be put on another account', (tester) async {
      final asked = <String>[];
      final book = await show(
        tester,
        FakeBook([tradedOf('m.0')]),
        picked: 'cash',
        asked: asked,
      );
      await tap(tester, find.text('交割戶'));
      expect(asked, ['這些股票從哪個帳戶交割 / bank / (交割戶, 現金)']);
      await tap(tester, find.text('入帳 1 筆'));
      expect(book.entries.single.account, 'cash');
    });

    testWidgets('of a name not known are of the stock the person picks', (
      tester,
    ) async {
      final asked = <String>[];
      final book = await show(
        tester,
        FakeBook([
          tradedOf('m.0', name: '沒聽過'),
          tradedOf('m.1', name: '沒聽過', shares: 5),
        ]),
        stock: '9902',
        asked: asked,
      );
      expect(
        find.textContaining('點這裡選是哪一檔', findRichText: true),
        findsNWidgets(2),
      );
      expect(frame.composed, isNull);
      await tap(tester, find.text('買進 沒聽過').first);
      expect(asked, ['stock 沒聽過']);
      await tap(tester, find.text('入帳 2 筆'));
      expect([for (final e in book.entries) e.holding], ['9902', '9902']);
    });

    testWidgets("of a name the exchanges list need no asking; the lists are "
        'looked in once', (tester) async {
      final book = FakeBook([tradedOf('m.0', name: '示範精選')]);
      book.trades.lists = const {'示範精選': '9903'};
      await show(tester, book);
      expect(find.text('入帳 1 筆'), findsOneWidget);
      await tap(tester, tickOf('m.0'));
      await tap(tester, tickOf('m.0'));
      expect(book.trades.asked, [
        {'示範精選'},
      ]);
      await tap(tester, find.text('入帳 1 筆'));
      expect(book.entries.single.holding, '9903');
    });

    testWidgets('known by name look in no list', (tester) async {
      final book = await show(
        tester,
        FakeBook([tradedOf('m.0'), captureOf('a')]),
      );
      expect(book.trades.asked, isEmpty);
    });

    testWidgets('open in 記一筆 as they would be booked', (tester) async {
      await show(tester, FakeBook([tradedOf('m.0')]));
      await tap(tester, find.text('買進 台灣範例'));
      final opened = frame.composed!;
      expect(
        (opened.id, opened.type, opened.holding, opened.fee),
        ('capture-m.0', EntryType.buy, '9901', 20),
      );
    });

    testWidgets('a sale beyond what is held can only be left out', (
      tester,
    ) async {
      final book = await show(
        tester,
        FakeBook([
          tradedOf('m.0', sell: true),
          tradedOf('m.1', name: '別檔', code: '9902'),
        ]),
      );
      await tap(tester, find.text('入帳 1 筆'));
      expect(book.stateOf('m.0'), CaptureState.waiting);
      await tap(tester, find.text('略過'));
      expect(book.stateOf('m.0'), CaptureState.ignored);
      expect(find.text('都處理完了'), findsOneWidget);
    });
  });
}
