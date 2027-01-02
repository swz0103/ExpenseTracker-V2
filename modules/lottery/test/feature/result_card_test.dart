import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/calc/draw_period.dart';
import 'package:ledger_lottery/src/feature/result_card.dart';

import '../support/screen.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    FakeBook book, {
    DrawPeriod? period,
    bool hidden = false,
  }) async {
    final scope = scopeOf(
      book,
      FakeFrame(today: book.day)..amountsHidden = hidden,
    );
    await onCard(
      tester,
      ResultCard(
        scope: scope,
        check: scope.checkOf(period ?? autumn),
        onType: () => book.asked.add('type'),
      ),
    );
  }

  testWidgets('before the first day to claim it says when that is', (
    tester,
  ) async {
    await show(
      tester,
      FakeBook(autumnEntries, day: DateTime.utc(2026, 11, 25)),
    );
    expect(find.text('12/6 開始領 · 領到 3/5'), findsOneWidget);
  });

  testWidgets('what was won stands beside how many, the rest on one line', (
    tester,
  ) async {
    await show(tester, FakeBook(autumnEntries));
    final many = tester.getRect(find.text('2 張中獎'));
    final sum = tester.getRect(find.text('1,200'));
    expect(sum.left, greaterThan(many.right));
    expect(sum.overlaps(many.translate(sum.left - many.left, 0)), isTrue);
    expect(find.text('領到 3/5 · 還有 73 天'), findsOneWidget);
  });

  testWidgets('on the last day it says so', (tester) async {
    await show(tester, FakeBook(autumnEntries, day: DateTime.utc(2027, 3, 5)));
    expect(find.text('領到 3/5 · 今天是最後一天'), findsOneWidget);
  });

  testWidgets('a last day that is a day off is the next working day', (
    tester,
  ) async {
    // 1–2 月 was paid until Monday 6 July 2026, the 5th being a Sunday.
    final spring = DrawPeriod(YearMonth(2026, 1));
    FakeBook on(int day) => FakeBook(
      [bought('AA10186005', month: 2)],
      numbers: {spring: autumnNumbers},
      day: DateTime.utc(2026, 7, day),
    );
    await show(tester, on(4), period: spring);
    expect(find.text('領到 7/6 · 還有 2 天'), findsOneWidget);
    await show(tester, on(6), period: spring);
    expect(find.text('領到 7/6 · 今天是最後一天'), findsOneWidget);
    await show(tester, on(7), period: spring);
    expect(find.text('已經過了領獎期限'), findsOneWidget);
  });

  testWidgets('what was won is dots while amounts are hidden, and read so', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, FakeBook(autumnEntries), hidden: true);
    expect(find.text('1,200'), findsNothing);
    expect(find.text('••••'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('金額已隱藏')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a period without invoices says which count', (tester) async {
    await show(tester, FakeBook(const []));
    expect(find.text('這一期沒有發票'), findsOneWidget);
    expect(find.text('掃過或匯入的才會對'), findsOneWidget);
  });

  testWidgets('not drawn yet: when; which count only while there are none', (
    tester,
  ) async {
    await show(
      tester,
      FakeBook([bought('BB00000001', month: 11, day: 8, amount: 1500)]),
      period: autumn.next,
    );
    expect(find.text('1/25 開獎 · 還有 34 天'), findsOneWidget);
    expect(find.text('掃過或匯入的才會對'), findsNothing);
    await show(tester, FakeBook(const []), period: autumn.next);
    expect(find.text('掃過或匯入的才會對'), findsOneWidget);
  });

  group('without its numbers', () {
    testWidgets('on the day of the draw they are on their way', (tester) async {
      await show(
        tester,
        FakeBook(autumnEntries, numbers: {}, day: DateTime.utc(2026, 11, 25)),
      );
      expect(find.text('今天下午開獎，財政部公布後就會自動對'), findsOneWidget);
    });

    testWidgets('a download that failed says why', (tester) async {
      final book = FakeBook(autumnEntries, numbers: {})..problem = '沒有連上，稍後再試';
      await show(tester, book);
      expect(find.text('沒有連上，稍後再試'), findsOneWidget);
      await tester.tap(find.text('重新下載'));
      await tester.tap(find.text('自己輸入'));
      expect(book.asked, ['fetch now', 'type']);
    });

    testWidgets('where nothing can be downloaded they are typed in', (
      tester,
    ) async {
      await show(
        tester,
        FakeBook(autumnEntries, numbers: {})..canFetch = false,
      );
      expect(find.text('重新下載'), findsNothing);
      expect(find.text('自己輸入'), findsOneWidget);
    });
  });
}
