import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

void main() {
  test('where no phone is to be asked, it is not offered', () async {
    const none = NoNotices();
    expect((none.offered, none.on), (false, false));
    void heard() => fail('it never changes');
    none.addListener(heard);
    await none.openSettings();
    none.removeListener(heard);
  });
}
