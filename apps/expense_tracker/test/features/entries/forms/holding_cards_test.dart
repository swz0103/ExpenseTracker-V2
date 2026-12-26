import 'package:domain/investments.dart' show Holding;
import 'package:expense_tracker/src/features/entries/forms/holding_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the holding picked is in sight, however far along the row '
      '(A56, G33)', (tester) async {
    var picked = '1018';
    late StateSetter set;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: StatefulBuilder(
              builder: (context, setState) {
                set = setState;
                return HoldingCodeRow(
                  holdings: [
                    for (var i = 0; i < 20; i++)
                      Holding(
                        '${1000 + i}',
                        '第$i檔',
                        shares: 1000,
                        price: 10,
                        cost: 10000,
                        change: 0,
                      ),
                  ],
                  picked: picked,
                  onPick: (_) {},
                  onAll: () {},
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    void inSight(String code) {
      final pill = tester.getRect(find.text(code));
      expect(pill.left, greaterThanOrEqualTo(0));
      expect(pill.right, lessThanOrEqualTo(360 - 48));
    }

    inSight('1018');
    set(() => picked = '1003');
    await tester.pump();
    await tester.pump();
    inSight('1003');
  });
}
