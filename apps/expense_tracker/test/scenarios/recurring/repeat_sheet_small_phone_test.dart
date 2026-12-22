/// Review 68 #3, as regression tests: the 重複 sheet on a real 320 x 568
/// phone keeps the seven weekdays on one row, and 完成 in reach under
/// the scrolling part, at 100% and 200% text.
library;

import 'package:design/components/button_face.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/android_text_scale.dart';
import '../../support/places.dart';

void main() {
  setUpAll(loadFonts);
  const height = 568.0;

  for (final (mode, big) in [
    ('每週', false),
    ('每週', true),
    ('每年', false),
    ('每年', true),
    ('每月', true),
  ]) {
    testWidgets('320x568 $mode ${big ? '200%' : '100%'}', (t) async {
      await show(
        t,
        320,
        big ? 2.0 : 1.0,
        height: height,
        scaler: big ? const AndroidTextScaler200() : null,
      );
      // Scrolled to: with large text the rows above take most of a screen.
      await go(t, [
        '更多',
        '定期交易',
        '全部項目',
        'Netflix',
        '^每月 5 日',
        mode,
      ], scroll: true);
      expect(t.takeException(), isNull);

      final done = t.getRect(find.text('完成').last);
      expect(done.bottom, lessThanOrEqualTo(height), reason: '完成 in view');

      if (mode == '每週') {
        final cells = [
          for (final w in ['日', '一', '二', '三', '四', '五', '六'])
            t.getRect(find.text(w).last),
        ];
        expect({for (final r in cells) r.center.dy.round()}, hasLength(1));
        for (final (i, r) in cells.indexed.skip(1)) {
          expect(r.left, greaterThan(cells[i - 1].left));
        }
        // Each cell is still a full-height target.
        final tap = t.getRect(
          find
              .ancestor(
                of: find.text('日').last,
                matching: find.byType(ButtonFace),
              )
              .first,
        );
        expect(tap.height, greaterThanOrEqualTo(48));
        expect(tap.width, greaterThanOrEqualTo(24));
      }
    });
  }
}
