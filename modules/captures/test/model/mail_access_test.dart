import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

void main() {
  test('where no mail is to be read, it is not offered', () async {
    const none = NoMail();
    expect((none.offered, none.on, none.busy), (false, false, false));
    expect((none.problem, none.stuck), (null, false));
    expect((none.bill, none.billFound), (MailLock.shut, null));
    await none.openBills(null);
    expect(
      (none.trades, none.tradesOn, none.tradesFound),
      (MailLock.shut, false, null),
    );
    await none.openTrades(null);
    await none.openTradesAsBills();
    void heard() => fail('it never changes');
    none.addListener(heard);
    await none.connect();
    await none.disconnect();
    none.removeListener(heard);
  });
}
