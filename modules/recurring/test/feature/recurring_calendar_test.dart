import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_reads.dart';
import '../support/planned.dart';

void main() {
  group('定期交易\'s calendar and its day', () {
    testWidgets('a day due books, or lets go and brings back', (tester) async {
      big(tester);
      final book = await showMain(tester);
      await tapDay(tester, 9);
      expect(find.text('過了 11 天'), findsOneWidget);
      expect(find.text('銀行 · 到期'), findsOneWidget);
      expect(find.text('美元 · 到期'), findsOneWidget);
      await tester.tap(find.text('入帳').first);
      await tester.tap(find.text('略過').last);
      await tester.pumpAndSettle();
      expect(book.asked, ['compose expense nf-10-9', 'skip mag 9']);
      expect(find.text('已略過 10/9，可在月曆上恢復'), findsOneWidget);
      expect(find.text('已略過 · 不會再記'), findsOneWidget);
      await tester.tap(find.text(Words.unarchive));
      await tester.pumpAndSettle();
      expect(book.asked.last, 'unskip mag 9');
      expect(find.text('略過'), findsNWidgets(2));
    });

    testWidgets('a refused change says so and changes nothing', (tester) async {
      big(tester);
      final book = planned()..refuse = true;
      await showMain(tester, book);
      await tapDay(tester, 9);
      await tester.tap(find.text('略過').last);
      await tester.pumpAndSettle();
      expect(book.asked, ['skip mag 9', 'refused']);
      expect(find.textContaining('可在月曆上恢復'), findsNothing);
    });

    testWidgets('a day booked opens its entry; a day let go says so; a day '
        'with nothing offers to add one', (tester) async {
      big(tester);
      final book = await showMain(tester);
      await tapDay(tester, 1);
      expect(find.text('已入帳'), findsOneWidget);
      expect(find.text('已入帳 · 10/1'), findsOneWidget);
      await tester.tap(find.text('房租'));
      await tapDay(tester, 12);
      expect(find.text('已略過'), findsOneWidget);
      await tester.tap(find.text('社團'));
      await tapDay(tester, 2);
      expect(find.text('這天沒有固定交易'), findsOneWidget);
      await tester.tap(find.text('＋ 新增'));
      await tapDay(tester, 30);
      expect(find.text('10 天後'), findsOneWidget);
      expect(book.asked, ['show rent-10-1', 'edit club null', 'edit null 2']);
    });

    testWidgets('on the dark theme too', (tester) async {
      big(tester);
      Shade.dark = true;
      addTearDown(() => Shade.dark = false);
      await showMain(tester);
      expect(find.text('有線電視'), findsOneWidget);
    });
  });

  testWidgets('R87-1: a day before the first open month offers nothing to '
      'book and is not 到期', (tester) async {
    big(tester);
    final book = FakeBook(
      [nf, mag],
      worths: {'nf': 480},
      opens: {'mag': DateTime.utc(2026, 11, 1)},
    );
    await showMain(tester, book);
    await tapDay(tester, 9);
    expect(find.text('銀行 · 第一期之前，不用記'), findsOneWidget);
    expect(find.text('美元 · 到期'), findsOneWidget);
    expect(find.text('入帳'), findsOneWidget);
    expect(find.text('略過'), findsOneWidget);
    // 還沒扣: Netflix only.
    expect(find.text('480'), findsWidgets);
    final only = FakeBook([mag], opens: {'mag': DateTime.utc(2026, 11, 1)});
    await showMain(tester, only);
    await tapDay(tester, 9);
    expect(find.text('到期'), findsNothing);
    expect(find.text('入帳'), findsNothing);
    expect(find.text('過了 11 天'), findsOneWidget);
  });
}
