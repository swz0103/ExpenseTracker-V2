import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/feature/quiet_row.dart';

import '../support/screen.dart';

void main() {
  testWidgets('says where it leads and what stands there, as one button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await onScreen(
      tester,
      QuietRow(label: '處理過的', value: '3', onTap: () => taps++),
    );
    expect(
      tester.getSemantics(find.text('處理過的')),
      isSemantics(label: '處理過的\n3', isButton: true, hasTapAction: true),
    );
    await tester.tap(find.text('處理過的'));
    expect(taps, 1);
    handle.dispose();
  });
}
