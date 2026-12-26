import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/capture_row.dart';

import '../support/screen.dart';

void main() {
  testWidgets('is read as one button; what stands at its right is apart', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await onScreen(
      tester,
      CaptureRow(
        mark: (Glyph.food, AppColors.accent),
        title: '早餐店',
        line: const TextSpan(text: '昨天 16:53 · 飲食'),
        spoken: '早餐店，支出 75 元',
        amount: '−75',
        onTap: () => taps++,
        end: const Text('旁邊'),
      ),
    );
    expect(find.bySemanticsLabel('早餐店，支出 75 元'), findsOneWidget);
    expect(find.bySemanticsLabel('旁邊'), findsOneWidget);
    await tester.tap(find.text('−75'));
    await tester.tap(find.text('旁邊'));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('its line stays one where there is little room; a message is '
      'told whole', (tester) async {
    Future<double> tall({required bool message}) async {
      await onScreen(
        tester,
        SizedBox(
          width: 130,
          child: CaptureRow(
            mark: (Glyph.food, AppColors.accent),
            title: '店',
            line: const TextSpan(text: '昨天 · 交通通勤'),
            message: message,
            spoken: '',
            onTap: null,
          ),
        ),
      );
      return tester.getSize(find.text('昨天 · 交通通勤')).height;
    }

    final one = await tall(message: false);
    expect(await tall(message: true), greaterThan(one * 1.5));
  });

  testWidgets('with large words the amount goes on the line under the shop, '
      'which has the width to itself', (tester) async {
    Future<(Rect, Rect)> laid(double text) async {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await onScreen(
        tester,
        CaptureRow(
          mark: (Glyph.food, AppColors.accent),
          title: '早餐店',
          line: const TextSpan(text: '昨天'),
          second: const TextSpan(text: '飲食'),
          spoken: '',
          amount: '−75',
          onTap: null,
        ),
      );
      expect(find.text('飲食', findRichText: true), findsOneWidget);
      return (
        tester.getRect(find.text('早餐店')),
        tester.getRect(find.text('−75')),
      );
    }

    final (shop, paid) = await laid(1);
    expect(paid.top, lessThan(shop.bottom));
    final (large, under) = await laid(2);
    expect(under.top, greaterThanOrEqualTo(large.bottom));
  });

  test('a shop not told is called by where it was heard of', () {
    expect(shopOf(captureOf('a')), '早餐店');
    expect(shopOf(captureOf('a'), known: '豆漿店'), '豆漿店');
    expect(shopOf(captureOf('a', merchant: '')), '沒寫商家');
    expect(shopOf(captureOf('a', merchant: '', kind: '餐飲')), '餐飲');
    expect(shopOf(captureOf('a', kind: '餐飲')), '早餐店');
    expect(
      shopOf(captureOf('a', merchant: '', text: '原文', amount: 0)),
      '國泰世華通知',
    );
  });

  test('when it was, as a list of recent events tells it', () {
    final today = DateTime.utc(2026, 12, 21);
    expect(whenOf(captureOf('a'), today), '昨天 16:53');
    // An e-invoice has only its day.
    expect(whenOf(invoiced('i'), today), '昨天');
    // So has a line of a bill.
    expect(whenOf(captureOf('a', from: 'cathayBill'), today), '昨天');
  });
}
